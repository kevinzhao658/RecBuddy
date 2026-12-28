-- Rules the apps already follow, now kept by the database too, before watches
-- start sending data on their own. Dev and live had no rows that break them
-- when this was written (2026-12-27).

-- Times are in minutes; the most is a week. Zero distance means "not set" on older workouts.
alter table workouts
  add constraint workouts_dist_range        check (dist >= 0),
  add constraint workouts_est_minutes_range check (est_minutes between 0 and 10080),
  add constraint workouts_dur_range         check (dur between 0 and 10080);
alter table library_workouts
  add constraint library_workouts_dist_range        check (dist >= 0),
  add constraint library_workouts_est_minutes_range check (est_minutes between 0 and 10080);
alter table workout_actuals
  add constraint workout_actuals_dist_range       check (dist >= 0),
  add constraint workout_actuals_hr_range         check (hr between 20 and 300),
  add constraint workout_actuals_source_id_length check (char_length(source_id) <= 200);

-- A workout's plan must belong to the workout's own athlete. Otherwise it would
-- be deleted along with someone else's plan.
create unique index plans_id_athlete on plans (id, athlete_id);
alter table workouts
  drop constraint workouts_plan_id_fkey,
  add constraint workouts_plan_id_fkey foreign key (plan_id, athlete_id)
    references plans (id, athlete_id) on delete cascade;

-- Deleting a workout or an account looks for its messages.
create index messages_workout_id_idx on messages (workout_id) where workout_id is not null;
create index messages_from_user_id_idx on messages (from_user_id);
