-- Announcement en / he / ar content versions (Events / Benefits parity).
-- Canonical title/body stay the active editing language's text; locale
-- columns hold each version. translate-content fills the other two on save.

alter table public.announcements
  add column if not exists title_en text,
  add column if not exists title_he text,
  add column if not exists title_ar text,
  add column if not exists body_en text,
  add column if not exists body_he text,
  add column if not exists body_ar text,
  add column if not exists source_language text not null default 'en';

update public.announcements
set
  title_en = coalesce(nullif(btrim(title_en), ''), title),
  body_en = coalesce(nullif(btrim(coalesce(body_en, '')), ''), body);

alter table public.announcements
  drop constraint if exists announcements_source_language_check;

alter table public.announcements
  add constraint announcements_source_language_check
  check (source_language in ('en', 'he', 'ar'));

comment on column public.announcements.source_language is
  'Language the announcement was first authored in. Does not change on edit.';

create or replace function public.admin_list_announcements()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  if not public.is_admin() then
    return jsonb_build_object('status', 'forbidden');
  end if;

  return jsonb_build_object(
    'status', 'ok',
    'announcements', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', a.id,
          'title', a.title,
          'body', a.body,
          'title_en', a.title_en,
          'title_he', a.title_he,
          'title_ar', a.title_ar,
          'body_en', a.body_en,
          'body_he', a.body_he,
          'body_ar', a.body_ar,
          'source_language', a.source_language,
          'published_at', a.published_at,
          'created_at', a.created_at,
          'updated_at', a.updated_at,
          'media', coalesce((
            select jsonb_agg(
              jsonb_build_object(
                'id', m.id,
                'media_type', m.media_type,
                'url', m.url,
                'sort_order', m.sort_order
              )
              order by m.sort_order, m.created_at
            )
            from public.announcement_media m
            where m.announcement_id = a.id
          ), '[]'::jsonb)
        )
        order by a.published_at desc
      )
      from public.announcements a
    ), '[]'::jsonb)
  );
end;
$$;

drop function if exists public.admin_upsert_announcement(text, text, jsonb, uuid);

create or replace function public.admin_upsert_announcement(
  _title text,
  _body text,
  _media jsonb default '[]'::jsonb,
  _id uuid default null,
  _source_language text default 'en',
  _title_en text default null,
  _title_he text default null,
  _title_ar text default null,
  _body_en text default null,
  _body_he text default null,
  _body_ar text default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  _item jsonb;
  _type text;
  _url text;
  _order integer := 0;
  _announcement_id uuid;
  _lang text := coalesce(nullif(btrim(_source_language), ''), 'en');
begin
  if not public.is_admin() then
    return jsonb_build_object('status', 'forbidden');
  end if;

  if _lang not in ('en', 'he', 'ar') then
    _lang := 'en';
  end if;

  if nullif(btrim(coalesce(_title, '')), '') is null then
    return jsonb_build_object('status', 'invalid');
  end if;

  if _media is null or jsonb_typeof(_media) <> 'array' then
    return jsonb_build_object('status', 'invalid');
  end if;

  for _item in
    select e.value
    from jsonb_array_elements(_media) as e
  loop
    _type := _item->>'media_type';
    _url := nullif(btrim(coalesce(_item->>'url', '')), '');
    if _type not in ('image', 'video') or _url is null then
      return jsonb_build_object('status', 'invalid');
    end if;
  end loop;

  if _id is null then
    insert into public.announcements (
      title,
      body,
      created_by,
      source_language,
      title_en,
      title_he,
      title_ar,
      body_en,
      body_he,
      body_ar
    )
    values (
      btrim(_title),
      coalesce(_body, ''),
      auth.uid(),
      _lang,
      nullif(btrim(coalesce(_title_en, '')), ''),
      nullif(btrim(coalesce(_title_he, '')), ''),
      nullif(btrim(coalesce(_title_ar, '')), ''),
      nullif(btrim(coalesce(_body_en, '')), ''),
      nullif(btrim(coalesce(_body_he, '')), ''),
      nullif(btrim(coalesce(_body_ar, '')), '')
    )
    returning id into _announcement_id;
  else
    update public.announcements
      set title = btrim(_title),
          body = coalesce(_body, ''),
          title_en = nullif(btrim(coalesce(_title_en, '')), ''),
          title_he = nullif(btrim(coalesce(_title_he, '')), ''),
          title_ar = nullif(btrim(coalesce(_title_ar, '')), ''),
          body_en = nullif(btrim(coalesce(_body_en, '')), ''),
          body_he = nullif(btrim(coalesce(_body_he, '')), ''),
          body_ar = nullif(btrim(coalesce(_body_ar, '')), ''),
          updated_at = now()
    where id = _id
    returning id into _announcement_id;

    if _announcement_id is null then
      return jsonb_build_object('status', 'not_found');
    end if;

    delete from public.announcement_media
    where announcement_id = _announcement_id;
  end if;

  for _item in
    select e.value
    from jsonb_array_elements(_media) as e
  loop
    insert into public.announcement_media (
      announcement_id, media_type, url, sort_order
    )
    values (
      _announcement_id,
      _item->>'media_type',
      btrim(_item->>'url'),
      coalesce((_item->>'sort_order')::integer, _order)
    );
    _order := _order + 1;
  end loop;

  begin
    perform public.notify_announcement_published_rows(_announcement_id);
  exception when others then
    raise warning 'announcement_published fan-out failed for announcement % (%): %',
      _announcement_id, sqlstate, sqlerrm;
  end;

  return jsonb_build_object('status', 'ok', 'id', _announcement_id);
end;
$$;

create or replace function public.notify_announcement_published_rows(_announcement_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  _announcement public.announcements%rowtype;
  _count integer;
begin
  select * into _announcement
  from public.announcements
  where id = _announcement_id;
  if not found then
    return 0;
  end if;
  if _announcement.published_notified_at is not null then
    return 0;
  end if;

  update public.announcements
    set published_notified_at = now()
  where id = _announcement_id
    and published_notified_at is null;
  if not found then
    return 0;
  end if;

  insert into public.notifications (user_id, type, data)
  select
    p.id,
    'announcement_published',
    jsonb_build_object(
      'announcement_id', _announcement.id,
      'title', _announcement.title,
      'title_en', coalesce(_announcement.title_en, _announcement.title),
      'title_he', _announcement.title_he,
      'title_ar', _announcement.title_ar
    )
  from public.profiles p
  where p.deleted_at is null
    and (_announcement.created_by is null or p.id <> _announcement.created_by)
    and public.is_student_eligible(p.id);

  get diagnostics _count = row_count;
  return _count;
end;
$$;

revoke all on function public.admin_upsert_announcement(
  text, text, jsonb, uuid, text, text, text, text, text, text, text
) from public, anon;

grant execute on function public.admin_upsert_announcement(
  text, text, jsonb, uuid, text, text, text, text, text, text, text
) to authenticated;
