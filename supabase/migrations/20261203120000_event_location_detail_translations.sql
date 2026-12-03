-- Hall / level / room per language, same shape as title and location.
--
-- location_detail stays the canonical value the editor just typed.
-- location_detail_en/he/ar hold each language version. "Save this version
-- only" writes one slot; "Save changes" lets translate-content fill the
-- other two from the canonical text. Existing notes are copied into every
-- slot so nothing disappears until an admin edits a language.

alter table public.events
  add column if not exists location_detail_en text,
  add column if not exists location_detail_he text,
  add column if not exists location_detail_ar text;

alter table public.event_sessions
  add column if not exists location_detail_en text,
  add column if not exists location_detail_he text,
  add column if not exists location_detail_ar text;

comment on column public.events.location_detail_en is
  'English hall / level / room. Empty falls back to location_detail.';
comment on column public.events.location_detail_he is
  'Hebrew hall / level / room. Empty falls back to location_detail.';
comment on column public.events.location_detail_ar is
  'Arabic hall / level / room. Empty falls back to location_detail.';
comment on column public.event_sessions.location_detail_en is
  'English hall / level / room for this session.';
comment on column public.event_sessions.location_detail_he is
  'Hebrew hall / level / room for this session.';
comment on column public.event_sessions.location_detail_ar is
  'Arabic hall / level / room for this session.';

update public.events
set
  location_detail_en = coalesce(location_detail_en, location_detail),
  location_detail_he = coalesce(location_detail_he, location_detail),
  location_detail_ar = coalesce(location_detail_ar, location_detail)
where location_detail is not null
  and (
    location_detail_en is null
    or location_detail_he is null
    or location_detail_ar is null
  );

update public.event_sessions
set
  location_detail_en = coalesce(location_detail_en, location_detail),
  location_detail_he = coalesce(location_detail_he, location_detail),
  location_detail_ar = coalesce(location_detail_ar, location_detail)
where location_detail is not null
  and (
    location_detail_en is null
    or location_detail_he is null
    or location_detail_ar is null
  );

create or replace function public.create_event_or_program(_event jsonb, _sessions jsonb default null::jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  _new_id uuid;
  _can_create boolean;
  _mode text;
  _check_in_method text;
  _latitude double precision;
  _longitude double precision;
begin
  select exists(
    select 1 from public.user_roles where user_id = auth.uid() and role in ('host','admin')
  ) into _can_create;

  if not _can_create then
    return jsonb_build_object('status', 'forbidden');
  end if;

  _mode := case
    when _event->>'acceptance_mode' in ('auto', 'approval') then _event->>'acceptance_mode'
    when coalesce(_event->>'event_kind', 'single') = 'program' then 'approval'
    else 'auto'
  end;

  _check_in_method := case
    when _event->>'check_in_method' in ('location', 'qr', 'both')
      then _event->>'check_in_method'
    else 'both'
  end;

  _latitude := case
    when jsonb_typeof(_event->'latitude') = 'number'
     and jsonb_typeof(_event->'longitude') = 'number'
     and (_event->>'latitude')::double precision between -90 and 90
     and (_event->>'longitude')::double precision between -180 and 180
    then (_event->>'latitude')::double precision
    else null
  end;
  _longitude := case
    when _latitude is null then null
    else (_event->>'longitude')::double precision
  end;

  insert into public.events (
    title, description, category, location, starts_at, ends_at, points,
    image_url, organizer_name, organizer_description, external_link,
    created_by, event_kind, approval_status, visibility, capacity,
    acceptance_mode,
    check_in_method,
    title_ar, title_he, description_ar, description_he,
    location_ar, location_he, organizer_name_ar, organizer_name_he,
    organizer_description_ar, organizer_description_he,
    title_en, description_en, location_en, organizer_name_en, organizer_description_en,
    latitude, longitude,
    location_detail,
    location_detail_en, location_detail_he, location_detail_ar
  ) values (
    _event->>'title',
    nullif(_event->>'description', ''),
    nullif(_event->>'category', ''),
    nullif(_event->>'location', ''),
    (_event->>'starts_at')::timestamptz,
    (_event->>'ends_at')::timestamptz,
    coalesce((_event->>'points')::int, 20),
    nullif(_event->>'image_url', ''),
    nullif(_event->>'organizer_name', ''),
    nullif(_event->>'organizer_description', ''),
    nullif(_event->>'external_link', ''),
    auth.uid(),
    coalesce(_event->>'event_kind', 'single'),
    'pending',
    coalesce(_event->>'visibility', 'everyone'),
    nullif(_event->>'capacity', '')::int,
    _mode,
    _check_in_method,
    nullif(_event->>'title_ar', ''),
    nullif(_event->>'title_he', ''),
    nullif(_event->>'description_ar', ''),
    nullif(_event->>'description_he', ''),
    nullif(_event->>'location_ar', ''),
    nullif(_event->>'location_he', ''),
    nullif(_event->>'organizer_name_ar', ''),
    nullif(_event->>'organizer_name_he', ''),
    nullif(_event->>'organizer_description_ar', ''),
    nullif(_event->>'organizer_description_he', ''),
    nullif(_event->>'title_en', ''),
    nullif(_event->>'description_en', ''),
    nullif(_event->>'location_en', ''),
    nullif(_event->>'organizer_name_en', ''),
    nullif(_event->>'organizer_description_en', ''),
    _latitude,
    _longitude,
    nullif(_event->>'location_detail', ''),
    nullif(_event->>'location_detail_en', ''),
    nullif(_event->>'location_detail_he', ''),
    nullif(_event->>'location_detail_ar', '')
  )
  returning id into _new_id;

  if _event ? 'visibility_targets' then
    insert into public.event_visibility_targets (event_id, target_type, target_value)
    select _new_id, t->>'target_type', t->>'target_value'
    from jsonb_array_elements(_event->'visibility_targets') as t;
  end if;

  if _sessions is not null then
    insert into public.event_sessions (
      event_id, title, starts_at, ends_at, location,
      title_en, title_he, title_ar,
      location_en, location_he, location_ar,
      latitude, longitude,
      location_detail,
      location_detail_en, location_detail_he, location_detail_ar
    )
    select
      _new_id,
      s->>'title',
      (s->>'starts_at')::timestamptz,
      (s->>'ends_at')::timestamptz,
      nullif(s->>'location', ''),
      nullif(s->>'title_en', ''),
      nullif(s->>'title_he', ''),
      nullif(s->>'title_ar', ''),
      nullif(s->>'location_en', ''),
      nullif(s->>'location_he', ''),
      nullif(s->>'location_ar', ''),
      case
        when jsonb_typeof(s->'latitude') = 'number'
         and jsonb_typeof(s->'longitude') = 'number'
         and (s->>'latitude')::double precision between -90 and 90
         and (s->>'longitude')::double precision between -180 and 180
        then (s->>'latitude')::double precision
        else null
      end,
      case
        when jsonb_typeof(s->'latitude') = 'number'
         and jsonb_typeof(s->'longitude') = 'number'
         and (s->>'latitude')::double precision between -90 and 90
         and (s->>'longitude')::double precision between -180 and 180
        then (s->>'longitude')::double precision
        else null
      end,
      nullif(s->>'location_detail', ''),
      nullif(s->>'location_detail_en', ''),
      nullif(s->>'location_detail_he', ''),
      nullif(s->>'location_detail_ar', '')
    from jsonb_array_elements(_sessions) as s;
  end if;

  return jsonb_build_object('status', 'ok', 'id', _new_id);
end;
$function$;

create or replace function public.update_event_or_program(_event_id uuid, _event jsonb, _sessions jsonb default null::jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  _row public.events%rowtype;
  _is_admin boolean;
  _is_group_manager boolean;
  _can_manage boolean;
  _new_mode text;
  _check_in_method text;
  _latitude double precision;
  _longitude double precision;
  _location_detail text;
begin
  select * into _row from public.events where id = _event_id;
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;

  select exists(select 1 from public.user_roles where user_id = auth.uid() and role = 'admin')
  into _is_admin;

  _is_group_manager := public.group_manager_can_act_on_event(_event_id);

  select
    _is_admin
    or _is_group_manager
    or (
      exists(select 1 from public.user_roles where user_id = auth.uid() and role = 'host')
      and (
        _row.created_by = auth.uid()
        or exists(select 1 from public.host_event_access h where h.event_id = _event_id and h.host_user_id = auth.uid())
      )
    )
  into _can_manage;

  if not _can_manage then
    return jsonb_build_object('status', 'forbidden');
  end if;

  _new_mode := case
    when _event->>'acceptance_mode' in ('auto', 'approval') then _event->>'acceptance_mode'
    else _row.acceptance_mode
  end;

  _check_in_method := case
    when _event->>'check_in_method' in ('location', 'qr', 'both')
      then _event->>'check_in_method'
    else coalesce(_row.check_in_method, 'both')
  end;

  if _event ? 'latitude' then
    _latitude := case
      when jsonb_typeof(_event->'latitude') = 'number'
       and jsonb_typeof(_event->'longitude') = 'number'
       and (_event->>'latitude')::double precision between -90 and 90
       and (_event->>'longitude')::double precision between -180 and 180
      then (_event->>'latitude')::double precision
      else null
    end;
    _longitude := case
      when _latitude is null then null
      else (_event->>'longitude')::double precision
    end;
  else
    _latitude := _row.latitude;
    _longitude := _row.longitude;
  end if;

  _location_detail := case
    when _event ? 'location_detail' then nullif(_event->>'location_detail', '')
    else _row.location_detail
  end;

  update public.events set
    title = coalesce(_event->>'title', title),
    description = nullif(_event->>'description', ''),
    category = nullif(_event->>'category', ''),
    location = nullif(_event->>'location', ''),
    starts_at = coalesce((_event->>'starts_at')::timestamptz, starts_at),
    ends_at = coalesce((_event->>'ends_at')::timestamptz, ends_at),
    points = coalesce((_event->>'points')::int, points),
    image_url = nullif(_event->>'image_url', ''),
    organizer_name = nullif(_event->>'organizer_name', ''),
    organizer_description = nullif(_event->>'organizer_description', ''),
    external_link = nullif(_event->>'external_link', ''),
    visibility = coalesce(_event->>'visibility', visibility),
    capacity = nullif(_event->>'capacity', '')::int,
    acceptance_mode = _new_mode,
    check_in_method = _check_in_method,
    latitude = _latitude,
    longitude = _longitude,
    location_detail = _location_detail,
    title_ar = nullif(_event->>'title_ar', ''),
    title_he = nullif(_event->>'title_he', ''),
    description_ar = nullif(_event->>'description_ar', ''),
    description_he = nullif(_event->>'description_he', ''),
    location_ar = nullif(_event->>'location_ar', ''),
    location_he = nullif(_event->>'location_he', ''),
    organizer_name_ar = nullif(_event->>'organizer_name_ar', ''),
    organizer_name_he = nullif(_event->>'organizer_name_he', ''),
    organizer_description_ar = nullif(_event->>'organizer_description_ar', ''),
    organizer_description_he = nullif(_event->>'organizer_description_he', ''),
    title_en = nullif(_event->>'title_en', ''),
    description_en = nullif(_event->>'description_en', ''),
    location_en = nullif(_event->>'location_en', ''),
    organizer_name_en = nullif(_event->>'organizer_name_en', ''),
    organizer_description_en = nullif(_event->>'organizer_description_en', ''),
    location_detail_en = nullif(_event->>'location_detail_en', ''),
    location_detail_he = nullif(_event->>'location_detail_he', ''),
    location_detail_ar = nullif(_event->>'location_detail_ar', ''),
    approval_status = case
      when _is_admin or _is_group_manager then approval_status
      when approval_status = 'approved' then 'pending'
      else approval_status
    end,
    rejection_reason = case
      when _is_admin or _is_group_manager then rejection_reason
      when approval_status = 'approved' then null
      else rejection_reason
    end
  where id = _event_id;

  if _new_mode = 'auto'
     or (coalesce(_row.acceptance_mode, 'auto') = 'auto' and _new_mode = 'approval') then
    insert into public.program_accepted_participants
      (event_id, user_id, added_by, from_registration)
    select _event_id, r.user_id, auth.uid(), true
    from public.event_registrations r
    where r.event_id = _event_id
      and r.status = 'registered'
    on conflict (event_id, user_id) do nothing;
  end if;

  delete from public.event_visibility_targets where event_id = _event_id;
  if _event ? 'visibility_targets' then
    insert into public.event_visibility_targets (event_id, target_type, target_value)
    select _event_id, t->>'target_type', t->>'target_value'
    from jsonb_array_elements(_event->'visibility_targets') as t;
  end if;

  if _sessions is not null then
    delete from public.event_sessions where event_id = _event_id;
    insert into public.event_sessions (
      event_id, title, starts_at, ends_at, location,
      title_en, title_he, title_ar,
      location_en, location_he, location_ar,
      latitude, longitude,
      location_detail,
      location_detail_en, location_detail_he, location_detail_ar
    )
    select
      _event_id,
      s->>'title',
      (s->>'starts_at')::timestamptz,
      (s->>'ends_at')::timestamptz,
      nullif(s->>'location', ''),
      nullif(s->>'title_en', ''),
      nullif(s->>'title_he', ''),
      nullif(s->>'title_ar', ''),
      nullif(s->>'location_en', ''),
      nullif(s->>'location_he', ''),
      nullif(s->>'location_ar', ''),
      case
        when jsonb_typeof(s->'latitude') = 'number'
         and jsonb_typeof(s->'longitude') = 'number'
         and (s->>'latitude')::double precision between -90 and 90
         and (s->>'longitude')::double precision between -180 and 180
        then (s->>'latitude')::double precision
        else null
      end,
      case
        when jsonb_typeof(s->'latitude') = 'number'
         and jsonb_typeof(s->'longitude') = 'number'
         and (s->>'latitude')::double precision between -90 and 90
         and (s->>'longitude')::double precision between -180 and 180
        then (s->>'longitude')::double precision
        else null
      end,
      nullif(s->>'location_detail', ''),
      nullif(s->>'location_detail_en', ''),
      nullif(s->>'location_detail_he', ''),
      nullif(s->>'location_detail_ar', '')
    from jsonb_array_elements(_sessions) as s;
  end if;

  return jsonb_build_object('status', 'ok');
end;
$function$;
