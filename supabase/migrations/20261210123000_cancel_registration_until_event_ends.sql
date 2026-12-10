-- Cancel registration stays available for the whole event, not only
-- before it starts. The event screen shows the button until `ends_at`
-- (and hides it once any attendance row exists). The previous guard
-- refused the call as soon as `starts_at` passed, so the button either
-- disappeared or came back as an error.

create or replace function public.cancel_event_registration(_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  _event public.events%rowtype;
begin
  select * into _event from public.events where id = _event_id;
  if not found then
    return jsonb_build_object('status', 'not_registered');
  end if;

  if not exists (
    select 1 from public.event_registrations
    where event_id = _event_id and user_id = auth.uid() and status = 'registered'
  ) then
    return jsonb_build_object('status', 'not_registered');
  end if;

  if exists (
    select 1 from public.event_attendance
    where event_id = _event_id and user_id = auth.uid()
  ) then
    return jsonb_build_object('status', 'already_started');
  end if;

  if now() > _event.ends_at then
    return jsonb_build_object('status', 'already_started');
  end if;

  update public.event_registrations
  set status = 'cancelled'
  where event_id = _event_id and user_id = auth.uid();

  return jsonb_build_object('status', 'ok');
end;
$$;

grant execute on function public.cancel_event_registration(uuid) to authenticated;
