-- Weekly series: the admin form sends one event body plus one start/end
-- pair per week. Each week is its own event (own registration, attendance,
-- and points), tied together by series_id so a later edit of one week does
-- not rewrite the others.
--
-- Students get a single "event published" notice, for the earliest week.
-- The rest show up in the events list without a push per date.

alter table public.events
  add column if not exists series_id uuid;

comment on column public.events.series_id is
  'Shared id for events created together as a weekly series. Null for a one-off event.';

create index if not exists events_series_id_idx
  on public.events (series_id)
  where series_id is not null;

-- Same body as 20261124180000, plus the series skip below the only_me check.
create or replace function public.notify_event_published()
returns trigger
language plpgsql
security definer
set search_path to public, pg_temp
as $$
declare
  _event public.events%rowtype;
  _audience_edit boolean := false;
begin
  if tg_op = 'UPDATE'
     and old.approval_status is not distinct from new.approval_status then
    if old.visibility is not distinct from new.visibility
       and not public.event_audience_targets_changed(new.id) then
      return new;
    end if;
    _audience_edit := true;
  end if;

  if new.approval_status is distinct from 'approved' then
    return new;
  end if;

  begin
    select * into _event from public.events where id = new.id;
    if not found or _event.approval_status is distinct from 'approved' then
      return new;
    end if;

    if coalesce(_event.visibility, 'everyone') = 'only_me' then
      return new;
    end if;

    -- Deferred, so series_id is already written. Only the earliest week
    -- notifies. Approving or changing the audience of one week later still
    -- notifies, because that path is an UPDATE, not this insert.
    if tg_op = 'INSERT'
       and _event.series_id is not null
       and exists (
         select 1
         from public.events earlier
         where earlier.series_id = _event.series_id
           and earlier.id <> _event.id
           and (
             earlier.starts_at < _event.starts_at
             or (
               earlier.starts_at = _event.starts_at
               and earlier.id < _event.id
             )
           )
       ) then
      return new;
    end if;

    insert into public.notifications (user_id, type, data)
    select
      p.id,
      'event_published',
      jsonb_build_object(
        'event_id',  _event.id,
        'title',     _event.title,
        'title_en',  _event.title_en,
        'title_he',  _event.title_he,
        'title_ar',  _event.title_ar,
        'starts_at', _event.starts_at,
        'points',    _event.points
      )
    from public.profiles p
    where p.deleted_at is null
      and (_event.created_by is null or p.id <> _event.created_by)
      and (
        not _audience_edit
        or not public.profile_was_in_event_audience(
          p.id, old.visibility, _event.id
        )
      )
      and (
        coalesce(_event.visibility, 'everyone') <> 'specific_faculties'
        or (
          (
            not exists (
              select 1
              from public.event_visibility_targets t
              where t.event_id = _event.id
                and t.target_type = 'faculty'
            )
            or exists (
              select 1
              from public.event_visibility_targets t
              where t.event_id = _event.id
                and t.target_type = 'faculty'
                and (
                  t.target_value = any (coalesce(p.faculties, '{}'::text[]))
                  or t.target_value = p.faculty
                )
            )
          )
          and (
            not exists (
              select 1
              from public.event_visibility_targets t
              where t.event_id = _event.id
                and t.target_type = 'degree'
            )
            or exists (
              select 1
              from public.event_visibility_targets t
              where t.event_id = _event.id
                and t.target_type = 'degree'
                and t.target_value = p.degree
            )
          )
        )
      )
      and (
        coalesce(_event.visibility, 'everyone') <> 'specific_groups'
        or exists (
          select 1
          from public.event_visibility_targets t
          join public.audience_group_members m
            on m.group_id::text = t.target_value
          where t.event_id = _event.id
            and t.target_type = 'audience_group'
            and m.user_id = p.id
        )
      );
  exception when others then
    raise warning 'event_published fan-out failed for event % (%): %',
      new.id, sqlstate, sqlerrm;
  end;

  return new;
end;
$$;

-- Inserts each week through create_event_or_program so column lists stay in
-- one place. A failure raises, which rolls the whole series back.
create or replace function public.create_weekly_events(
  _event jsonb,
  _occurrences jsonb
)
returns jsonb
language plpgsql
security definer
set search_path to public
as $$
declare
  _series_id uuid := gen_random_uuid();
  _occ jsonb;
  _copy jsonb;
  _result jsonb;
  _start timestamptz;
  _end timestamptz;
  _ids uuid[] := '{}';
  _count int;
begin
  if _occurrences is null or jsonb_typeof(_occurrences) is distinct from 'array' then
    raise exception 'weekly series needs an occurrence list';
  end if;

  _count := jsonb_array_length(_occurrences);
  if _count < 2 or _count > 52 then
    raise exception 'weekly series must contain between 2 and 52 occurrences';
  end if;

  for _occ in select value from jsonb_array_elements(_occurrences)
  loop
    _start := nullif(_occ->>'starts_at', '')::timestamptz;
    _end := nullif(_occ->>'ends_at', '')::timestamptz;
    if _start is null or _end is null or _end <= _start then
      raise exception 'each weekly occurrence needs an end after its start';
    end if;

    _copy := coalesce(_event, '{}'::jsonb) || jsonb_build_object(
      'event_kind', 'single',
      'starts_at', _occ->>'starts_at',
      'ends_at', _occ->>'ends_at'
    );

    _result := public.create_event_or_program(_copy, null);
    if coalesce(_result->>'status', '') is distinct from 'ok'
       or (_result->>'id') is null then
      raise exception 'create_weekly_events: %', _result;
    end if;

    _ids := array_append(_ids, (_result->>'id')::uuid);
  end loop;

  update public.events
  set series_id = _series_id
  where id = any (_ids);

  return jsonb_build_object(
    'status', 'ok',
    'series_id', _series_id,
    'count', cardinality(_ids),
    'ids', to_jsonb(_ids)
  );
end;
$$;

revoke all on function public.create_weekly_events(jsonb, jsonb) from public;
grant execute on function public.create_weekly_events(jsonb, jsonb) to authenticated;

-- After translate-content fills the first week, copy those language columns
-- onto the rest so the series does not pay for a translation per week.
create or replace function public.copy_event_series_translations(_source_id uuid)
returns void
language plpgsql
security definer
set search_path to public
as $$
declare
  _series uuid;
  _created_by uuid;
begin
  select series_id, created_by
    into _series, _created_by
  from public.events
  where id = _source_id;

  if _series is null then
    return;
  end if;

  if auth.uid() is distinct from _created_by
     and not public.is_admin(auth.uid()) then
    return;
  end if;

  update public.events sibling
  set
    title_en = source.title_en,
    title_he = source.title_he,
    title_ar = source.title_ar,
    description_en = source.description_en,
    description_he = source.description_he,
    description_ar = source.description_ar,
    location_en = source.location_en,
    location_he = source.location_he,
    location_ar = source.location_ar,
    location_detail_en = source.location_detail_en,
    location_detail_he = source.location_detail_he,
    location_detail_ar = source.location_detail_ar,
    organizer_name_en = source.organizer_name_en,
    organizer_name_he = source.organizer_name_he,
    organizer_name_ar = source.organizer_name_ar,
    organizer_description_en = source.organizer_description_en,
    organizer_description_he = source.organizer_description_he,
    organizer_description_ar = source.organizer_description_ar
  from public.events source
  where source.id = _source_id
    and sibling.series_id = source.series_id
    and sibling.id <> source.id;
end;
$$;

revoke all on function public.copy_event_series_translations(uuid) from public;
grant execute on function public.copy_event_series_translations(uuid) to authenticated;
