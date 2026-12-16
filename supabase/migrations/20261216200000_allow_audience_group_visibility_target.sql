-- Specific Groups stores each chosen group as an event_visibility_targets
-- row with target_type = 'audience_group' (20261124180000). The column
-- check that predates that migration still rejects the value, so creating
-- or editing such an event fails with 23514
-- (event_visibility_targets_target_type_check).
--
-- Faculty and degree rows stay valid. Stop if some other type is already
-- stored, so this does not invalidate existing rows.

do $$
declare
  _unexpected text;
begin
  select string_agg(distinct target_type, ', ' order by target_type)
    into _unexpected
  from public.event_visibility_targets
  where target_type not in ('faculty', 'degree', 'audience_group');

  if _unexpected is not null then
    raise exception
      'event_visibility_targets has target_type values this migration does not allow: %',
      _unexpected;
  end if;
end $$;

alter table public.event_visibility_targets
  drop constraint if exists event_visibility_targets_target_type_check;

alter table public.event_visibility_targets
  add constraint event_visibility_targets_target_type_check
  check (target_type in ('faculty', 'degree', 'audience_group'));
