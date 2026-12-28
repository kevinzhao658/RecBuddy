-- One plan per athlete: the single record holding their race, dates, and goal.

-- An INDEX on purpose, not a unique constraint. With a constraint, PostgREST
-- treats the relationship as one-to-one and returns `plans` as an object, and
-- the website's roster query expects a list.
create unique index plans_one_per_athlete on plans (athlete_id);
drop index if exists plans_athlete_id_idx;

/** Get the athlete's plan, creating it the first time. Safe to call at once
 *  from two devices. */
create function ensure_plan(p_athlete_id uuid) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_id uuid;
begin
  if auth.uid() is null or not (p_athlete_id = auth.uid() or coach_can_edit(p_athlete_id)) then
    raise exception 'you can''t add to this plan';
  end if;
  insert into plans (athlete_id) values (p_athlete_id) on conflict (athlete_id) do nothing;
  select id into v_id from plans where athlete_id = p_athlete_id;
  -- A coach who starts training is an athlete too.
  if p_athlete_id = auth.uid() then
    update profiles set is_athlete = true where id = auth.uid() and not is_athlete;
  end if;
  return v_id;
end;
$$;
revoke all on function ensure_plan(uuid) from public, anon;
grant execute on function ensure_plan(uuid) to authenticated;

-- Joining a coach never touches workouts. The invite's race fills an empty
-- plan, and never replaces a race the athlete already set.
create or replace function redeem_invite(p_code text)
returns void language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v invites%rowtype;
  v_rel team_role;
begin
  if (select email_confirmed_at from auth.users where id = auth.uid()) is null then
    raise exception 'confirm your email before joining a coach';
  end if;
  select * into v from invites where code = p_code for update;
  if not found then raise exception 'invalid invite code'; end if;
  if v.consumed_at is not null then raise exception 'invite code already used'; end if;
  if v.expires_at is not null and v.expires_at <= now() then raise exception 'invite code expired'; end if;
  if exists (select 1 from coach_athlete where athlete_id = auth.uid() and coach_id = v.coach_id) then
    raise exception 'you''re already connected to this coach';
  end if;

  v_rel := case when exists (select 1 from coach_athlete where athlete_id = auth.uid() and relationship = 'head')
    then 'assistant'::team_role else 'head'::team_role end;

  update profiles set is_athlete = true where id = auth.uid() and not is_athlete;

  insert into coach_athlete (coach_id, athlete_id, relationship, permission)
  values (v.coach_id, auth.uid(), v_rel,
          case when v_rel = 'head' then 'admin'::coach_permission else 'edit'::coach_permission end)
  on conflict (coach_id, athlete_id) do nothing;

  insert into plans (athlete_id) values (auth.uid()) on conflict (athlete_id) do nothing;
  update plans
     set goal_race = v.goal_race, goal_distance = v.goal_distance, goal_date = v.goal_date,
         goal_time = v.goal_time, start_date = coalesce(start_date, v.goal_start_date)
   where athlete_id = auth.uid() and goal_race is null and goal_date is null;

  update invites set consumed_at = now(), consumed_by = auth.uid() where id = v.id;
end;
$$;

-- Setting a race goal starts the plan, so it works without a coach.
create or replace function update_my_goal(
  p_goal_race text, p_goal_distance text, p_goal_date date, p_goal_time text, p_start_date date default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform ensure_plan(auth.uid());
  update plans
  set goal_race     = p_goal_race,
      goal_distance = p_goal_distance,
      goal_date     = p_goal_date,
      goal_time     = p_goal_time,
      start_date    = coalesce(p_start_date, start_date)
  where athlete_id = auth.uid();
end;
$$;
