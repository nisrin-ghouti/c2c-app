-- Personalised groups are a student audience. Search and add only accept
-- accounts that hold the student role. A host or admin who also has student
-- still matches. People already in a group stay until someone removes them.

create or replace function public.search_people_by_email(_query text)
returns jsonb
language plpgsql
stable
security definer
set search_path to public
as $$
declare
  _term text;
begin
  if not public._caller_is_host_or_admin() then
    return '[]'::jsonb;
  end if;

  _term := btrim(coalesce(_query, ''));
  if length(_term) < 2 then
    return '[]'::jsonb;
  end if;

  return coalesce(
    (
      select jsonb_agg(jsonb_build_object(
        'user_id', p.id,
        'full_name', coalesce(nullif(btrim(p.full_name), ''), p.email, ''),
        'email', p.email
      ) order by p.email)
      from (
        select p.id, p.full_name, p.email
        from public.profiles p
        where p.deleted_at is null
          and p.banned_at is null
          and p.email is not null
          and exists (
            select 1 from public.user_roles r
            where r.user_id = p.id and r.role = 'student'
          )
          and (
            p.email ilike '%' || _term || '%'
            or coalesce(p.full_name, '') ilike '%' || _term || '%'
          )
        order by p.email
        limit 8
      ) p
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.search_people_by_email(text) from public;
grant execute on function public.search_people_by_email(text) to authenticated;

create or replace function public.add_audience_group_member(
  _group_id uuid,
  _user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path to public
as $$
begin
  if not exists (select 1 from public.audience_groups where id = _group_id) then
    return jsonb_build_object('status', 'not_found');
  end if;

  if not public._can_edit_audience_group(_group_id) then
    return jsonb_build_object('status', 'forbidden');
  end if;

  if not exists (
    select 1 from public.profiles
    where id = _user_id and deleted_at is null
  ) then
    return jsonb_build_object('status', 'not_found');
  end if;

  if not exists (
    select 1 from public.user_roles
    where user_id = _user_id and role = 'student'
  ) then
    return jsonb_build_object('status', 'not_student');
  end if;

  insert into public.audience_group_members (group_id, user_id, added_by)
  values (_group_id, _user_id, auth.uid())
  on conflict (group_id, user_id) do nothing;

  return jsonb_build_object('status', 'ok');
end;
$$;

revoke all on function public.add_audience_group_member(uuid, uuid) from public;
grant execute on function public.add_audience_group_member(uuid, uuid) to authenticated;
