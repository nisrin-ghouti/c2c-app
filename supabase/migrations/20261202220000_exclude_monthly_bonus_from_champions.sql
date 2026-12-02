-- Champions ranking must ignore month-end prize ledger rows.
-- `finalize_month` inserts top-3 awards with reason `monthly_bonus` on the
-- 1st of the next month; ranking SQL only excluded the older `monthly_prize`
-- reason, so those bonuses started the new month's board (live Dec 2026
-- leaderboard was exactly last month's 100/30 awards).
--
-- Exclude both reason codes from monthly score RPCs.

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
  if uid is null then return jsonb_build_object('status','unranked'); end if;

  select sum(amount) into my_points
  from public.point_transactions
  where user_id = uid
    and created_at >= date_trunc('month', now())
    and reason not in ('monthly_prize', 'monthly_bonus');

  if my_points is null or my_points <= 0 then
    return jsonb_build_object('status','unranked');
  end if;

  with monthly_points as (
    select pt.user_id, sum(pt.amount) as points
    from public.point_transactions pt
    where pt.created_at >= date_trunc('month', now())
      and pt.reason not in ('monthly_prize', 'monthly_bonus')
    group by pt.user_id
  ), ranked as (
    select user_id, points, rank() over (order by points desc) as rnk
    from monthly_points
  )
  select rnk into my_rank from ranked where user_id = uid;

  with monthly_points as (
    select pt.user_id, sum(pt.amount) as points
    from public.point_transactions pt
    where pt.created_at >= date_trunc('month', now())
      and pt.reason not in ('monthly_prize', 'monthly_bonus')
    group by pt.user_id
  ), ranked as (
    select user_id, points, rank() over (order by points desc) as rnk
    from monthly_points
  )
  select r.points, p.full_name into above_pts, above_name
  from ranked r join public.profiles p on p.id = r.user_id
  where r.rnk = my_rank - 1
  order by p.full_name asc nulls last
  limit 1;

  return jsonb_build_object(
    'status', 'ok',
    'rank', my_rank,
    'points', my_points,
    'above_name', above_name,
    'gap', case when above_pts is not null then above_pts - my_points else null end
  );
end $function$;

-- Recreated to match the app contract (user_id, full_name, avatar_hue,
-- avatar_url, points, rnk) and the same prize exclusion as get_my_monthly_rank.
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
  with monthly_points as (
    select pt.user_id, sum(pt.amount) as points
    from public.point_transactions pt
    where pt.created_at >= date_trunc('month', now())
      and pt.reason not in ('monthly_prize', 'monthly_bonus')
    group by pt.user_id
    having sum(pt.amount) > 0
  ), ranked as (
    select
      mp.user_id,
      mp.points,
      rank() over (order by mp.points desc) as rnk
    from monthly_points mp
  )
  select
    r.user_id,
    p.full_name,
    p.avatar_url,
    coalesce(p.avatar_hue, 220) as avatar_hue,
    r.points,
    r.rnk
  from ranked r
  join public.profiles p on p.id = r.user_id
  order by r.rnk asc, p.full_name asc nulls last
  limit greatest(coalesce(_limit, 100), 0);
$function$;
