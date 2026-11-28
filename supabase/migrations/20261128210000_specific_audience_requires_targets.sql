-- A "specific faculties" event with no faculty and no degree was treated as
-- visible to every student. That is the opposite of the setting. An empty
-- specific audience now stays hidden from students, the same way an empty
-- group list already does. Hosts and co-hosts still see it through
-- can_manage_event, which runs before this case.

create or replace function public.event_is_visible_to(
  _event_id uuid,
  _user_id  uuid default auth.uid()
)
returns boolean
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  _visibility      text;
  _has_faculty     boolean;
  _has_degree      boolean;
  _faculty_ok      boolean;
  _degree_ok       boolean;
begin
  select e.visibility into _visibility
  from public.events e
  where e.id = _event_id;

  if not found then
    return true;
  end if;

  if _user_id is not null and public.can_manage_event(_event_id, _user_id) then
    return true;
  end if;

  case coalesce(_visibility, 'everyone')

    when 'only_me' then
      return false;

    when 'specific_groups' then
      if _user_id is null then
        return false;
      end if;

      return exists (
        select 1
        from public.event_visibility_targets t
        join public.audience_group_members m
          on m.group_id::text = t.target_value
        where t.event_id = _event_id
          and t.target_type = 'audience_group'
          and m.user_id = _user_id
      );

    when 'specific_faculties' then
      if _user_id is null then
        return false;
      end if;

      select
        exists (
          select 1 from public.event_visibility_targets t
          where t.event_id = _event_id and t.target_type = 'faculty'
        ),
        exists (
          select 1 from public.event_visibility_targets t
          where t.event_id = _event_id and t.target_type = 'degree'
        )
      into _has_faculty, _has_degree;

      if not _has_faculty and not _has_degree then
        return false;
      end if;

      _faculty_ok := not _has_faculty or exists (
        select 1
        from public.profiles p
        join public.event_visibility_targets t
          on t.event_id = _event_id
         and t.target_type = 'faculty'
         and (
           t.target_value = any (coalesce(p.faculties, '{}'::text[]))
           or t.target_value = p.faculty
         )
        where p.id = _user_id
      );

      _degree_ok := not _has_degree or exists (
        select 1
        from public.profiles p
        join public.event_visibility_targets t
          on t.event_id = _event_id
         and t.target_type = 'degree'
         and t.target_value = p.degree
        where p.id = _user_id
      );

      return _faculty_ok and _degree_ok;

    else
      return true;

  end case;

  return true;
end;
$$;

revoke all on function public.event_is_visible_to(uuid, uuid) from public;
grant execute on function public.event_is_visible_to(uuid, uuid) to authenticated, anon;
