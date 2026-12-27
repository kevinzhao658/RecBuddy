-- The most characters each typed field takes. The apps stop at the same
-- numbers (coach-web lib/limits.ts, iPhone TextLimit.swift).
--
-- Triggers instead of check constraints, on purpose. A check, even NOT VALID,
-- is tested on every update of a row, so an older workout with a long title
-- could no longer be marked done or moved. These look only at text that changed.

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
       and v_text is distinct from v_old->>tg_argv[i * 3] then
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
begin
  if auth.uid() is null or jsonb_typeof(new.sets) is distinct from 'array' then return new; end if;
  if tg_op = 'UPDATE' and new.sets is not distinct from old.sets then return new; end if;
  if jsonb_array_length(new.sets) > 30 then
    raise exception 'A workout can have up to 30 steps.' using errcode = 'check_violation';
  end if;
  if exists (select 1 from jsonb_array_elements(new.sets) s where char_length(s->>0) > 40) then
    raise exception 'Step names can have up to 40 characters.' using errcode = 'check_violation';
  end if;
  if exists (select 1 from jsonb_array_elements(new.sets) s where char_length(s->>1) > 100) then
    raise exception 'Step details can have up to 100 characters.' using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

create trigger text_limits before insert or update on workouts
  for each row execute function enforce_text_limits('title', '30', 'Titles', 'note', '1000', 'Notes');
create trigger step_limits before insert or update on workouts
  for each row execute function enforce_step_limits();
create trigger text_limits before insert or update on library_workouts
  for each row execute function enforce_text_limits('title', '30', 'Titles', 'note', '1000', 'Notes');
create trigger step_limits before insert or update on library_workouts
  for each row execute function enforce_step_limits();
create trigger text_limits before insert or update on workout_actuals
  for each row execute function enforce_text_limits('note', '1000', 'Notes');
create trigger text_limits before insert or update on plans
  for each row execute function enforce_text_limits('goal_race', '40', 'Race names');
create trigger text_limits before insert or update on invites
  for each row execute function enforce_text_limits('goal_race', '40', 'Race names', 'athlete_name', '50', 'Names');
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
