-- Add the profile columns the admin Excel export already reads off
-- admin_list_event_registrants (degree, year, hobbies, languages, bio)
-- to the two reads that feed a program's Accepted list and per-session
-- attendance. Additive JSON keys only. Existing clients ignore them.
--
-- A person added by student ID never appears on the registrants read, so
-- without these keys their export row has no year or degree.

create or replace function public.admin_list_program_accepted(
  _event_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  if not exists (select 1 from public.events where id = _event_id) then
    return '[]'::jsonb;
  end if;

  if not public.can_manage_event(_event_id) then
    return '[]'::jsonb;
  end if;

  return coalesce(
    (
      select jsonb_agg(jsonb_build_object(
        'user_id',        p.id,
        'full_name',      p.full_name,
        'email',          p.email,
        'student_id',     p.student_id,
        'gender',         p.gender,
        'faculty',        coalesce((p.faculties)[1], p.faculty),
        'field_of_study', coalesce((p.fields_of_study)[1], p.field_of_study),
        'interests',      coalesce(p.interests, '{}'::text[]),
        'degree',         p.degree,
        'year',           p.year,
        'hobbies',        coalesce(p.hobbies, '{}'::text[]),
        'languages',      coalesce(p.languages, '{}'::text[]),
        'bio',            p.bio,
        'registered_at',  a.added_at,
        'accepted_at',    a.added_at,
        'from_registration', a.from_registration,
        'is_registrant',  exists (
          select 1 from public.event_registrations r
          where r.event_id = _event_id
            and r.user_id = p.id
            and r.status = 'registered'
        ),
        'attended_at',    (
          select min(att.scanned_at)
          from public.event_attendance att
          where att.event_id = _event_id
            and att.user_id = p.id
        ),
        'attended_sessions', (
          select count(distinct att.session_id)
          from public.event_attendance att
          where att.event_id = _event_id
            and att.user_id = p.id
            and att.session_id is not null
        )
      ) order by a.added_at)
      from public.program_accepted_participants a
      join public.profiles p on p.id = a.user_id
      where a.event_id = _event_id
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.admin_list_program_accepted(uuid) from public;
grant execute on function public.admin_list_program_accepted(uuid) to authenticated;

create or replace function public.admin_list_session_attendance(
  _event_id   uuid,
  _session_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  _use_accepted boolean;
  _rows         jsonb;
begin
  if not exists (select 1 from public.events where id = _event_id) then
    return jsonb_build_object('status', 'not_found');
  end if;

  if not public.can_manage_event(_event_id) then
    return jsonb_build_object('status', 'forbidden');
  end if;

  if _session_id is not null and not exists (
    select 1 from public.event_sessions
    where id = _session_id and event_id = _event_id
  ) then
    return jsonb_build_object('status', 'not_found');
  end if;

  select exists (
    select 1 from public.program_accepted_participants
    where event_id = _event_id
  ) into _use_accepted;

  select coalesce(jsonb_agg(entry order by entry->>'full_name'), '[]'::jsonb)
    into _rows
  from (
    select jsonb_build_object(
             'user_id',     roster.user_id,
             'full_name',   coalesce(nullif(btrim(p.full_name), ''), p.email, ''),
             'email',       p.email,
             'student_id',  p.student_id,
             'gender',      p.gender,
             'faculty',     coalesce((p.faculties)[1], p.faculty),
             'field_of_study', coalesce((p.fields_of_study)[1], p.field_of_study),
             'interests',   coalesce(p.interests, '{}'::text[]),
             'degree',      p.degree,
             'year',        p.year,
             'hobbies',     coalesce(p.hobbies, '{}'::text[]),
             'languages',   coalesce(p.languages, '{}'::text[]),
             'bio',         p.bio,
             'joined_at',   roster.joined_at,
             'attended_at', att.scanned_at,
             'attended',    att.scanned_at is not null
           ) as entry
    from (
      select a.user_id, a.added_at as joined_at
      from public.program_accepted_participants a
      where _use_accepted
        and a.event_id = _event_id

      union all

      select r.user_id, r.registered_at as joined_at
      from public.event_registrations r
      where not _use_accepted
        and r.event_id = _event_id
        and r.session_id is null
        and r.status = 'registered'
    ) as roster
    join public.profiles p on p.id = roster.user_id
    left join public.event_attendance att
      on att.event_id = _event_id
     and att.user_id  = roster.user_id
     and att.session_id is not distinct from _session_id
  ) as built;

  return jsonb_build_object(
    'status',     'ok',
    'population', case when _use_accepted then 'accepted' else 'registrants' end,
    'attended',   (
      select count(*) from jsonb_array_elements(_rows) e
      where (e->>'attended')::boolean
    ),
    'total',      jsonb_array_length(_rows),
    'participants', _rows
  );
end;
$$;

revoke all on function public.admin_list_session_attendance(uuid, uuid) from public;
grant execute on function public.admin_list_session_attendance(uuid, uuid) to authenticated;
