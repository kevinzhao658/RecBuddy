-- Who can change a workout, decided in one place.
--
-- The athlete has master rights over their plan. The one exception is a
-- workout planned by a coach who is still on their team. Completed workouts
-- are locked for everyone until the athlete marks them as not done.

-- ── Who created it ─────────────────────────────────────────────────────────
alter table workouts
  add column created_by uuid references profiles(id) on delete set null,
  -- Kept after created_by is cleared, so a deleted coach's workout isn't
  -- confused with one from before creators were recorded (both null).
  add column created_by_coach boolean;
create index workouts_created_by_idx on workouts (created_by);

alter table coach_athlete add column can_edit_athlete_workouts boolean not null default false;

create table coach_settings (
  coach_id           uuid primary key references profiles(id) on delete cascade,
  athletes_can_edit  boolean not null default false,
  celebration_emojis text[] not null default '{🎉}',
  race_window_weeks  int default 2          -- null = the ring never turns lime
);
alter table coach_settings enable row level security;
create policy coach_settings_read on coach_settings for select using (coach_id = auth.uid());
create policy coach_settings_insert on coach_settings for insert
  with check (coach_id = auth.uid() and exists (select 1 from profiles where id = auth.uid() and is_coach));
create policy coach_settings_update on coach_settings for update
  using (coach_id = auth.uid()) with check (coach_id = auth.uid());
create trigger block_suspended_writes before insert or update or delete on coach_settings
  for each row execute function block_suspended_writes();

create function workouts_creator() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'INSERT' then
    -- The service role (seeds, imports) keeps whatever it supplied.
    if auth.uid() is not null then
      new.created_by := auth.uid();
      new.created_by_coach := auth.uid() <> new.athlete_id;
    end if;
    return new;
  end if;
  if new.athlete_id <> old.athlete_id then raise exception 'a workout can''t move to another athlete'; end if;
  if new.created_by_coach is distinct from old.created_by_coach then raise exception 'the creator can''t change'; end if;
  -- Only an account deletion clears the creator (on delete set null).
  if new.created_by is distinct from old.created_by
     and not (new.created_by is null and not exists (select 1 from profiles where id = old.created_by)) then
    raise exception 'the creator can''t change';
  end if;
  return new;
end;
$$;
create trigger workouts_creator before insert or update on workouts
  for each row execute function workouts_creator();

-- ── The rule ───────────────────────────────────────────────────────────────
-- Also a PostgREST computed field: select('*, can_edit_workout').
create function can_edit_workout(w workouts) returns boolean
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_decider uuid;
begin
  if auth.uid() is null or w.status = 'done' then return false; end if;

  -- A coach needs Edit access, and the athlete's OK for the athlete's own workouts.
  if auth.uid() <> w.athlete_id then
    return coach_can_edit(w.athlete_id)
       and (w.created_by_coach is distinct from false
            or exists (select 1 from coach_athlete
                       where athlete_id = w.athlete_id and coach_id = auth.uid() and can_edit_athlete_workouts));
  end if;

  -- The athlete: find the coach whose setting decides, if one is still here.
  if w.created_by_coach is false then return true; end if;
  if w.created_by_coach then
    select coach_id into v_decider from coach_athlete
     where athlete_id = w.athlete_id and coach_id = w.created_by;
  else
    select coach_id into v_decider from coach_athlete
     where athlete_id = w.athlete_id and relationship = 'head' limit 1;
  end if;
  if v_decider is null or v_decider = w.athlete_id then return true; end if;
  return coalesce((select athletes_can_edit from coach_settings where coach_id = v_decider), false);
end;
$$;

-- Computed field. Looks the row up by id, so a made-up row reveals nothing.
create function created_by_name(w workouts) returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select p.name from workouts x join profiles p on p.id = x.created_by
  where x.id = w.id and (x.athlete_id = auth.uid() or is_coach_of(x.athlete_id));
$$;

revoke all on function can_edit_workout(workouts), created_by_name(workouts) from public, anon;
grant execute on function can_edit_workout(workouts), created_by_name(workouts) to authenticated;

-- ── Policies ───────────────────────────────────────────────────────────────
drop policy workouts_coach_write on workouts;
create policy workouts_insert on workouts for insert
  with check ((athlete_id = auth.uid() or coach_can_edit(athlete_id)) and status <> 'done');
create policy workouts_update on workouts for update
  using (can_edit_workout(workouts))
  with check ((athlete_id = auth.uid() or coach_can_edit(athlete_id)) and status <> 'done');
create policy workouts_delete on workouts for delete using (can_edit_workout(workouts));

-- Logged runs are the athlete's own record.
drop policy actuals_write on workout_actuals;
create policy actuals_write on workout_actuals for all
  using (athlete_id = auth.uid())
  with check (
    athlete_id = auth.uid()
    and (workout_id is null
         or exists (select 1 from workouts w
                    where w.id = workout_actuals.workout_id and w.athlete_id = workout_actuals.athlete_id))
  );
