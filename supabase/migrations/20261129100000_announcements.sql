-- Campus announcements ("הודעות מ־C2C").
--
-- An admin writes a title, a text body, and any number of image or video
-- attachments. Saving creates a live announcement: every eligible student can
-- read it immediately, and the first save fans out one `announcement_published`
-- notification. `admin_upsert_announcement` calls
-- `notify_announcement_published_rows`. The existing Database Webhook on
-- `notifications` INSERT turns that row into a push (`send-push`), so this
-- migration does not add a second delivery path.
--
-- A later edit updates the row the student is already watching and does not
-- notify again. `published_notified_at` is the one-way marker, same idea as
-- `surveys.published_notified_at` (0074).
--
-- Students read the tables directly (RLS). Realtime only delivers rows they
-- can already SELECT, which is every announcement — these are campus-wide,
-- not faculty-targeted. The app drops its cache on those events
-- (`announcementsLiveRefreshProvider`), so an open list or detail screen
-- updates without a restart or a pull-to-refresh.
--
-- Idempotent: re-running replaces functions and policies and inserts nothing.

-- 1. Tables -----------------------------------------------------------------
create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null default '',
  published_at timestamptz not null default now(),
  published_notified_at timestamptz,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint announcements_title_not_blank check (char_length(btrim(title)) > 0)
);

comment on table public.announcements is
  'Campus-wide messages from C2C. Visible to every signed-in student. '
  'published_notified_at is set once, when the push fan-out runs.';

comment on column public.announcements.published_notified_at is
  'When the announcement_published fan-out ran. A non-null value stops an '
  'edit from notifying the campus again.';

create table if not exists public.announcement_media (
  id uuid primary key default gen_random_uuid(),
  announcement_id uuid not null references public.announcements (id) on delete cascade,
  media_type text not null,
  url text not null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  constraint announcement_media_type_check check (media_type in ('image', 'video')),
  constraint announcement_media_url_not_blank check (char_length(btrim(url)) > 0)
);

comment on table public.announcement_media is
  'Images and videos attached to an announcement, shown under the body.';

create index if not exists announcements_published_at_idx
  on public.announcements (published_at desc);

create index if not exists announcement_media_announcement_id_idx
  on public.announcement_media (announcement_id, sort_order);

-- 2. RLS --------------------------------------------------------------------
-- Reads are open to any signed-in user. Writes go through the admin RPCs
-- below, which run as the owner and bypass RLS, so there is no insert,
-- update, or delete policy for the client roles.
alter table public.announcements enable row level security;
alter table public.announcement_media enable row level security;

drop policy if exists announcements_select_authenticated on public.announcements;
create policy announcements_select_authenticated
  on public.announcements
  for select
  to authenticated
  using (true);

drop policy if exists announcement_media_select_authenticated on public.announcement_media;
create policy announcement_media_select_authenticated
  on public.announcement_media
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.announcements a
      where a.id = announcement_id
    )
  );

revoke all on public.announcements from anon, authenticated;
revoke all on public.announcement_media from anon, authenticated;
grant select on public.announcements to authenticated;
grant select on public.announcement_media to authenticated;

-- 3. Storage ----------------------------------------------------------------
-- Public read so the student app can render the URL. Only admins upload.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'announcement-media',
  'announcement-media',
  true,
  52428800,
  array[
    'image/jpeg', 'image/png', 'image/webp', 'image/gif',
    'video/mp4', 'video/quicktime', 'video/webm'
  ]
)
on conflict (id) do update set
  public = true,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists announcement_media_public_read on storage.objects;
create policy announcement_media_public_read
  on storage.objects
  for select
  using (bucket_id = 'announcement-media');

drop policy if exists announcement_media_admin_write on storage.objects;
create policy announcement_media_admin_write
  on storage.objects
  for all
  to authenticated
  using (bucket_id = 'announcement-media' and public.is_admin())
  with check (bucket_id = 'announcement-media' and public.is_admin());

-- 4. Notification type ------------------------------------------------------
-- Superset of 0076. Restating the whole list is required: the CHECK
-- enumerates every permitted value.
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type = any (array[
    'points_earned', 'new_message', 'meeting_proposal', 'event_pending_approval',
    'event_published', 'benefit_published', 'report_submitted', 'event_decision',
    'group_meeting_pending', 'benefit_redeemed', 'benefit_card_resent',
    'survey_published',
    'event_reminder_tomorrow', 'event_reminder_today',
    'announcement_published'
  ]));

-- 5. Admin RPCs -------------------------------------------------------------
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

create or replace function public.admin_upsert_announcement(
  _title text,
  _body text,
  _media jsonb default '[]'::jsonb,
  _id uuid default null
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
begin
  if not public.is_admin() then
    return jsonb_build_object('status', 'forbidden');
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
    insert into public.announcements (title, body, created_by)
    values (btrim(_title), coalesce(_body, ''), auth.uid())
    returning id into _announcement_id;
  else
    update public.announcements
      set title = btrim(_title),
          body = coalesce(_body, ''),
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

  -- First save notifies. A later save calls the same function, which returns
  -- immediately once published_notified_at is set. A fan-out failure must not
  -- fail the save the admin already completed.
  begin
    perform public.notify_announcement_published_rows(_announcement_id);
  exception when others then
    raise warning 'announcement_published fan-out failed for announcement % (%): %',
      _announcement_id, sqlstate, sqlerrm;
  end;

  return jsonb_build_object('status', 'ok', 'id', _announcement_id);
end;
$$;

create or replace function public.admin_delete_announcement(_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if not public.is_admin() then
    return jsonb_build_object('status', 'forbidden');
  end if;

  delete from public.announcements where id = _id;
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;

  return jsonb_build_object('status', 'ok');
end;
$$;

revoke all on function public.admin_list_announcements() from public, anon;
revoke all on function public.admin_upsert_announcement(text, text, jsonb, uuid) from public, anon;
revoke all on function public.admin_delete_announcement(uuid) from public, anon;

grant execute on function public.admin_list_announcements() to authenticated;
grant execute on function public.admin_upsert_announcement(text, text, jsonb, uuid) to authenticated;
grant execute on function public.admin_delete_announcement(uuid) to authenticated;

-- 6. Push fan-out -----------------------------------------------------------
-- Eligible students only (same gate the student app uses to keep admin and
-- host-only accounts out), minus the author, minus soft-deleted profiles.
-- Called from admin_upsert_announcement, not from a row trigger, so the
-- claim update cannot re-enter itself.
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
      'title', _announcement.title
    )
  from public.profiles p
  where p.deleted_at is null
    and (_announcement.created_by is null or p.id <> _announcement.created_by)
    and public.is_student_eligible(p.id);

  get diagnostics _count = row_count;
  return _count;
end;
$$;

revoke all on function public.notify_announcement_published_rows(uuid) from public, anon, authenticated;

-- 7. Realtime ---------------------------------------------------------------
do $$
declare
  _table text;
begin
  foreach _table in array array['announcements', 'announcement_media'] loop
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = _table
    ) then
      execute format(
        'alter publication supabase_realtime add table public.%I',
        _table
      );
      raise notice 'realtime: added public.% to supabase_realtime', _table;
    else
      raise notice 'realtime: public.% was already published', _table;
    end if;
  end loop;
end $$;
