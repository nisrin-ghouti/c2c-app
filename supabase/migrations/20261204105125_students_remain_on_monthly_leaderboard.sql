-- A new month zeros the score, but the board is the student list, not only
-- the people who have already earned points. `having sum(amount) > 0` dropped
-- everyone after the reset (December's only positive row was a staff account
-- the app hides), so the screen showed "No ranking yet this month."
--
-- Every active student stays on the board. The rank column is 1, 2, 3…
-- for the whole list: highest score first, next score second, then students
-- still at zero. Name breaks a tie so places are not shared. The app podium
-- is the only surface limited to scores above zero.
-- Month-end prizes still do not count.
-- The admin account and the matching student account stay off this board.

create or replace function public.get_my_monthly_rank()
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  uid uuid := auth.uid();
  my_points bigint;
  my_rank bigint;
  above_pts bigint;
  above_name text;
begin
  if uid is null then
    return jsonb_build_object('status', 'unranked');
  end if;

  if not exists (
    select 1
    from public.profiles p
    where p.id = uid
      and p.deleted_at is null
      and p.banned_at is null
      and public.has_role(p.id, 'student'::public.app_role)
  ) then
    return jsonb_build_object('status', 'unranked');
  end if;

  select coalesce(sum(amount), 0) into my_points
  from public.point_transactions
  where user_id = uid
    and created_at >= date_trunc('month', now())
    and reason not in ('monthly_prize', 'monthly_bonus');

  with scored as (
    select
      p.id as user_id,
      p.full_name,
      coalesce(mp.points, 0) as points
    from public.profiles p
    left join (
      select pt.user_id, sum(pt.amount) as points
      from public.point_transactions pt
      where pt.created_at >= date_trunc('month', now())
        and pt.reason not in ('monthly_prize', 'monthly_bonus')
      group by pt.user_id
    ) mp on mp.user_id = p.id
    where p.deleted_at is null
      and p.banned_at is null
      and public.has_role(p.id, 'student'::public.app_role)
      and p.id not in (
        '10e4673c-4c62-41ac-b5aa-c6e15819b332'::uuid,
        'c8b6004d-782c-431c-b717-6dbde75a6bc6'::uuid
      )
  ), ranked as (
    select
      user_id,
      full_name,
      points,
      row_number() over (
        order by points desc, full_name asc nulls last
      ) as rnk
    from scored
  )
  select rnk into my_rank from ranked where user_id = uid;

  with scored as (
    select
      p.id as user_id,
      p.full_name,
      coalesce(mp.points, 0) as points
    from public.profiles p
    left join (
      select pt.user_id, sum(pt.amount) as points
      from public.point_transactions pt
      where pt.created_at >= date_trunc('month', now())
        and pt.reason not in ('monthly_prize', 'monthly_bonus')
      group by pt.user_id
    ) mp on mp.user_id = p.id
    where p.deleted_at is null
      and p.banned_at is null
      and public.has_role(p.id, 'student'::public.app_role)
      and p.id not in (
        '10e4673c-4c62-41ac-b5aa-c6e15819b332'::uuid,
        'c8b6004d-782c-431c-b717-6dbde75a6bc6'::uuid
      )
  ), ranked as (
    select
      user_id,
      full_name,
      points,
      row_number() over (
        order by points desc, full_name asc nulls last
      ) as rnk
    from scored
  )
  select r.points, r.full_name into above_pts, above_name
  from ranked r
  where r.rnk = my_rank - 1;

  return jsonb_build_object(
    'status', 'ok',
    'rank', my_rank,
    'points', my_points,
    'above_name', above_name,
    'gap', case when above_pts is not null then above_pts - my_points else null end
  );
end $function$;

create or replace function public.get_monthly_leaderboard(_limit integer default 100)
returns table (
  user_id uuid,
  full_name text,
  avatar_url text,
  avatar_hue integer,
  points bigint,
  rnk bigint
)
language sql
stable
security definer
set search_path to 'public'
as $function$
  with scored as (
    select
      p.id as user_id,
      p.full_name,
      p.avatar_url,
      coalesce(p.avatar_hue, 220) as avatar_hue,
      coalesce(mp.points, 0) as points
    from public.profiles p
    left join (
      select pt.user_id, sum(pt.amount) as points
      from public.point_transactions pt
      where pt.created_at >= date_trunc('month', now())
        and pt.reason not in ('monthly_prize', 'monthly_bonus')
      group by pt.user_id
    ) mp on mp.user_id = p.id
    where p.deleted_at is null
      and p.banned_at is null
      and public.has_role(p.id, 'student'::public.app_role)
      and p.id not in (
        '10e4673c-4c62-41ac-b5aa-c6e15819b332'::uuid,
        'c8b6004d-782c-431c-b717-6dbde75a6bc6'::uuid
      )
  ), ranked as (
    select
      s.user_id,
      s.full_name,
      s.avatar_url,
      s.avatar_hue,
      s.points,
      row_number() over (
        order by s.points desc, s.full_name asc nulls last
      ) as rnk
    from scored s
  )
  select
    r.user_id,
    r.full_name,
    r.avatar_url,
    r.avatar_hue,
    r.points,
    r.rnk
  from ranked r
  order by r.rnk asc
  limit greatest(coalesce(_limit, 100), 0);
$function$;
