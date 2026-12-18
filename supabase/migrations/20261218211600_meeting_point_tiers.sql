-- One-to-one meeting points: first stays 25, second drops from 20 to 10,
-- and the third meeting onward drops from 10 to 5.
--
-- Two functions award these tiers. scan_meeting_qr is the direct scan.
-- award_meeting_points is the pair-history path, including a group meeting
-- that finishes with a single scanner and is treated as a one-to-one.
-- Group meetings with two or more scanners stay 25 for the organizer and
-- 15 for each scanner. Past point_transactions are left as awarded.

create or replace function public.scan_meeting_qr(_raw text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_token     text := replace(coalesce(_raw, ''), 'c2c:meeting:', '');
  v_owner     uuid;
  v_proposal  uuid;
  v_expires   timestamptz;
  v_me        uuid := auth.uid();
  v_reverse   boolean;
  v_points    int := 0;
  v_prior     int;
  v_reason    text;
  v_today_pair boolean;
  v_me_partners_today int;
  v_owner_partners_today int;
begin
  if not public.is_student_eligible(v_me) then
    return jsonb_build_object('status', 'not_a_student');
  end if;

  select user_id, proposal_id, expires_at
    into v_owner, v_proposal, v_expires
  from public.meeting_scan_tokens
  where token = v_token;

  if v_owner is null then
    return jsonb_build_object('status', 'invalid');
  end if;
  if v_owner = v_me then
    return jsonb_build_object('status', 'own_code');
  end if;
  if now() > v_expires then
    return jsonb_build_object('status', 'expired', 'other_user_id', v_owner);
  end if;

  insert into public.meeting_checkins (proposal_id, scanner_id, scanned_id)
  values (v_proposal, v_me, v_owner)
  on conflict (proposal_id, scanner_id) do nothing;

  select exists (
    select 1 from public.meeting_checkins
    where proposal_id = v_proposal and scanner_id = v_owner and scanned_id = v_me
  ) into v_reverse;

  if v_reverse and not exists (
    select 1 from public.meeting_completions where proposal_id = v_proposal
  ) then
    select exists (
      select 1
      from public.meeting_completions mc
      join public.meeting_checkins ck on ck.proposal_id = mc.proposal_id
      where public.campus_date(mc.completed_at) = public.campus_date()
        and ((ck.scanner_id = v_me and ck.scanned_id = v_owner)
          or (ck.scanner_id = v_owner and ck.scanned_id = v_me))
    ) into v_today_pair;

    if not v_today_pair then
      select count(distinct case when ck.scanner_id = v_me then ck.scanned_id else ck.scanner_id end)
        into v_me_partners_today
      from public.meeting_checkins ck
      join public.meeting_completions mc on mc.proposal_id = ck.proposal_id
      where public.campus_date(mc.completed_at) = public.campus_date()
        and (ck.scanner_id = v_me or ck.scanned_id = v_me);

      select count(distinct case when ck.scanner_id = v_owner then ck.scanned_id else ck.scanner_id end)
        into v_owner_partners_today
      from public.meeting_checkins ck
      join public.meeting_completions mc on mc.proposal_id = ck.proposal_id
      where public.campus_date(mc.completed_at) = public.campus_date()
        and (ck.scanner_id = v_owner or ck.scanned_id = v_owner);

      if coalesce(v_me_partners_today, 0) < 5 and coalesce(v_owner_partners_today, 0) < 5 then
        select count(*) into v_prior
        from public.meeting_completions mc
        join public.meeting_checkins ck on ck.proposal_id = mc.proposal_id
        where (ck.scanner_id = v_me and ck.scanned_id = v_owner);

        if v_prior = 0 then
          v_points := 25; v_reason := 'meeting_first';
        elsif v_prior = 1 then
          v_points := 10; v_reason := 'meeting_second';
        else
          v_points := 5; v_reason := 'meeting_repeat';
        end if;

        insert into public.point_transactions (user_id, amount, reason, metadata)
        select uid, v_points, v_reason,
               jsonb_build_object('proposal_id', v_proposal, 'other_user_id',
                 case when uid = v_me then v_owner else v_me end)
        from (values (v_me), (v_owner)) as t(uid)
        where public.is_student_eligible(uid);
      end if;
    end if;

    insert into public.meeting_completions (proposal_id, points_each)
    values (v_proposal, v_points)
    on conflict (proposal_id) do nothing;
  end if;

  return jsonb_build_object(
    'status', 'ok',
    'other_user_id', v_owner,
    'i_scanned_them', true,
    'they_scanned_me', v_reverse,
    'completed', v_reverse,
    'points', v_points
  );
end;
$function$;

create or replace function public.award_meeting_points(
  _user_a uuid,
  _user_b uuid
)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  _ua uuid := least(_user_a, _user_b);
  _ub uuid := greatest(_user_a, _user_b);
  _prev_count int;
  _prev_last timestamptz;
  _new_count int;
  _points int;
  _reason text;
  _a_partners_today int;
  _b_partners_today int;
  _first_meeting boolean;
begin
  select meeting_count, last_meeting_at into _prev_count, _prev_last
  from meeting_pair_history where user_a = _ua and user_b = _ub for update;

  _first_meeting := _prev_count is null;

  if _prev_last is not null
     and public.campus_date(_prev_last) = public.campus_date() then
    return jsonb_build_object('points', 0, 'capped', true, 'first_meeting', _first_meeting);
  end if;

  select count(distinct case when user_a = _user_a then user_b else user_a end) into _a_partners_today
  from meeting_pair_history
  where (user_a = _user_a or user_b = _user_a)
    and public.campus_date(last_meeting_at) = public.campus_date();

  select count(distinct case when user_a = _user_b then user_b else user_a end) into _b_partners_today
  from meeting_pair_history
  where (user_a = _user_b or user_b = _user_b)
    and public.campus_date(last_meeting_at) = public.campus_date();

  if _a_partners_today >= 5 or _b_partners_today >= 5 then
    return jsonb_build_object('points', 0, 'capped', true, 'first_meeting', _first_meeting);
  end if;

  _new_count := coalesce(_prev_count, 0) + 1;
  _points := case when _new_count = 1 then 25 when _new_count = 2 then 10 else 5 end;
  _reason := case when _new_count = 1 then 'meeting_first' when _new_count = 2 then 'meeting_second' else 'meeting_repeat' end;

  insert into meeting_pair_history (user_a, user_b, meeting_count, last_meeting_at)
  values (_ua, _ub, _new_count, now())
  on conflict (user_a, user_b) do update set meeting_count = excluded.meeting_count, last_meeting_at = excluded.last_meeting_at;

  return jsonb_build_object('points', _points, 'capped', false, 'first_meeting', _first_meeting, 'reason', _reason);
end;
$$;
