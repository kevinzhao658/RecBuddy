-- The most characters each typed field takes. The apps stop at the same
-- numbers (coach-web lib/limits.ts, iPhone TextLimit.swift).
--
-- Triggers instead of check constraints, on purpose. A check, even NOT VALID,
-- is tested on every update of a row, so an older workout with a long title
-- could no longer be marked done or moved. These look only at text that changed.

/** True when this new workout's text is a copy: the athlete already has a
 *  workout with it, or it comes from the writer's library. Older text can be
 *  longer than the limits, and copying it shouldn't fail. Runs as the writer,
 *  so it only sees rows they can read. Only called for text that is too long. */
create function is_copied_text(p_athlete_id uuid, p_column text, p_value jsonb) returns boolean
language sql stable set search_path = public, pg_temp as $$
  select exists (select 1 from workouts w where w.athlete_id = p_athlete_id and to_jsonb(w)->p_column = p_value)
      or exists (select 1 from library_workouts l where l.coach_id = auth.uid() and to_jsonb(l)->p_column = p_value);
$$;

/** Arguments come in threes: column, limit, and the name used in the message. */
create function enforce_text_limits() returns trigger
language plpgsql set search_path = public, pg_temp as $$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_text text;
begin
  if auth.uid() is null then return new; end if; -- sign-up, seeds, and migrations
  for i in 0 .. tg_nargs / 3 - 1 loop
    v_text := v_new->>tg_argv[i * 3];
    if char_length(v_text) > tg_argv[i * 3 + 1]::int
       and v_text is distinct from v_old->>tg_argv[i * 3]
       and not (tg_op = 'INSERT' and tg_table_name = 'workouts'
                and is_copied_text((v_new->>'athlete_id')::uuid, tg_argv[i * 3], v_new->tg_argv[i * 3])) then
      raise exception '% can have up to % characters.', tg_argv[i * 3 + 2], tg_argv[i * 3 + 1]
        using errcode = 'check_violation';
    end if;
  end loop;
  return new;
end;
$$;

/** Workout steps are pairs: a name and its details. */
create function enforce_step_limits() returns trigger
language plpgsql set search_path = public, pg_temp as $$
declare v_problem text;
begin
  if auth.uid() is null or jsonb_typeof(new.sets) is distinct from 'array' then return new; end if;
  if tg_op = 'UPDATE' and new.sets is not distinct from old.sets then return new; end if;
  if jsonb_array_length(new.sets) > 30 then
    v_problem := 'A workout can have up to 30 steps.';
  elsif exists (select 1 from jsonb_array_elements(new.sets) s where char_length(s->>0) > 40) then
    v_problem := 'Step names can have up to 40 characters.';
  elsif exists (select 1 from jsonb_array_elements(new.sets) s where char_length(s->>1) > 100) then
    v_problem := 'Step details can have up to 100 characters.';
  end if;
  if v_problem is null then return new; end if;
  if tg_op = 'INSERT' and tg_table_name = 'workouts'
     and is_copied_text((to_jsonb(new)->>'athlete_id')::uuid, 'sets', new.sets) then return new; end if;
  raise exception '%', v_problem using errcode = 'check_violation';
end;
$$;

create trigger text_limits before insert or update on workouts
  for each row execute function enforce_text_limits('title', '35', 'Titles', 'note', '1000', 'Notes', 'pace', '20', 'Paces');
create trigger step_limits before insert or update on workouts
  for each row execute function enforce_step_limits();
create trigger text_limits before insert or update on library_workouts
  for each row execute function enforce_text_limits('title', '35', 'Titles', 'note', '1000', 'Notes', 'pace', '20', 'Paces');
create trigger step_limits before insert or update on library_workouts
  for each row execute function enforce_step_limits();
create trigger text_limits before insert or update on workout_actuals
  for each row execute function enforce_text_limits('note', '1000', 'Notes', 'pace', '20', 'Paces', 'time', '20', 'Times');
create trigger text_limits before insert or update on plans
  for each row execute function enforce_text_limits('goal_race', '40', 'Race names', 'goal_time', '20', 'Goal times',
    'goal_distance', '20', 'Goal distances', 'goal_pace', '20', 'Goal paces');
create trigger text_limits before insert or update on invites
  for each row execute function enforce_text_limits('goal_race', '40', 'Race names', 'athlete_name', '50', 'Names',
    'goal_time', '20', 'Goal times', 'goal_distance', '20', 'Goal distances');
create trigger text_limits before insert or update on profiles
  for each row execute function enforce_text_limits('name', '50', 'Names');
create trigger text_limits before insert or update on message_threads
  for each row execute function enforce_text_limits('title', '40', 'Chat names');
create trigger text_limits before insert or update on messages
  for each row execute function enforce_text_limits('body', '4000', 'Messages');

-- An invite sent before today must still work when it's used.
update invites set goal_race = left(goal_race, 40)
 where consumed_at is null and char_length(goal_race) > 40;

-- A long name from Google, Apple, or the sign-up form is shortened, so it never blocks an account.
create or replace function handle_new_user() returns trigger as $$
begin
  insert into public.profiles (id, role, is_athlete, is_coach, name, email, experience_level, primary_goal)
  values (
    new.id,
    'athlete',
    true,
    false,
    left(coalesce(
      nullif(btrim(new.raw_user_meta_data->>'name'), ''),
      nullif(btrim(new.raw_user_meta_data->>'full_name'), ''),
      split_part(new.email, '@', 1)
    ), 50),
    new.email,
    (new.raw_user_meta_data->>'experience_level')::public.athlete_level,
    (new.raw_user_meta_data->>'primary_goal')::public.athlete_goal
  );
  return new;
end;
$$ language plpgsql security definer set search_path = public, pg_temp;
