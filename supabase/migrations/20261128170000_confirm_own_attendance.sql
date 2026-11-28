-- A registered student confirms their own attendance from the start of the
-- event (or session) until it ends. Same row and the same points as a QR
-- scan. The phone shows the prompt; this function only records the tap.
--
-- QR stays as it is. A scan and this confirm share `event_attendance`, so
-- whichever happens first is the one that awards points.
--
-- Programs are per session: a session id is required, and the window is that
-- session's start and end. A one-time event ignores a session id and uses
-- the event's own times.
--
-- Approval events still require an acceptance. Registering is not enough,
-- and the confirm does not walk anyone onto the list.

create or replace function public.confirm_own_attendance(
  _event_id uuid,
  _session_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  _event public.events%rowtype;
  _starts timestamptz;
  _ends timestamptz;
  _title text;
  _points int;
begin
  if auth.uid() is null or not public.is_student_eligible(auth.uid()) then
    return jsonb_build_object('status', 'not_a_student', 'points', 0);
  end if;

  select * into _event from public.events where id = _event_id;
  if not found or _event.approval_status is distinct from 'approved' then
    return jsonb_build_object('status', 'invalid', 'points', 0);
  end if;

  _title := _event.title;
  _points := coalesce(_event.points, 0);

  if _event.event_kind = 'program' then
    if _session_id is null then
      return jsonb_build_object('status', 'invalid', 'points', 0, 'event_title', _title);
    end if;
    select starts_at, ends_at into _starts, _ends
      from public.event_sessions
      where id = _session_id and event_id = _event_id;
    if not found then
      return jsonb_build_object('status', 'invalid', 'points', 0, 'event_title', _title);
    end if;
  else
    _session_id := null;
    _starts := _event.starts_at;
    _ends := _event.ends_at;
  end if;

  if _starts is null or _ends is null or now() < _starts or now() > _ends then
    return jsonb_build_object('status', 'not_open', 'points', 0, 'event_title', _title);
  end if;

  if not exists (
    select 1 from public.event_registrations
    where event_id = _event_id
      and user_id = auth.uid()
      and status = 'registered'
  ) then
    return jsonb_build_object('status', 'not_registered', 'points', 0, 'event_title', _title);
  end if;

  if coalesce(_event.acceptance_mode, 'auto') = 'approval'
     and not exists (
       select 1 from public.program_accepted_participants
       where event_id = _event_id and user_id = auth.uid()
     ) then
    return jsonb_build_object('status', 'not_accepted', 'points', 0, 'event_title', _title);
  end if;

  if exists (
    select 1 from public.event_attendance
    where event_id = _event_id
      and user_id = auth.uid()
      and coalesce(session_id, '00000000-0000-0000-0000-000000000000'::uuid)
        = coalesce(_session_id, '00000000-0000-0000-0000-000000000000'::uuid)
  ) then
    return jsonb_build_object('status', 'already_scanned', 'points', 0, 'event_title', _title);
  end if;

  insert into public.event_attendance (event_id, session_id, user_id, points_awarded)
  values (_event_id, _session_id, auth.uid(), _points);

  insert into public.point_transactions (user_id, amount, reason, metadata)
  values (
    auth.uid(),
    _points,
    'event_attendance',
    jsonb_build_object(
      'event_id', _event_id,
      'session_id', _session_id,
      'event_title', _title,
      'method', 'self_confirm'
    )
  );

  return jsonb_build_object('status', 'ok', 'points', _points, 'event_title', _title);
end;
$$;

revoke all on function public.confirm_own_attendance(uuid, uuid) from public;
grant execute on function public.confirm_own_attendance(uuid, uuid) to authenticated;
