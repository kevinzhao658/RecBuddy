-- Google and Apple sign-in (see docs/superpowers/specs/2026-11-27-google-apple-sign-in-design.md).
--
-- Accounts created through Google or Apple carry the person's name as
-- `full_name` (and Google also as `name`), not the `name` key our email signup
-- sends. Read both before falling back to the email prefix, so a Google or
-- Apple athlete doesn't show up to their coach as "jane.doe123".
create or replace function handle_new_user() returns trigger as $$
begin
  insert into public.profiles (id, role, is_athlete, is_coach, name, email, experience_level, primary_goal)
  values (
    new.id,
    'athlete',
    true,
    false,
    coalesce(
      nullif(btrim(new.raw_user_meta_data->>'name'), ''),
      nullif(btrim(new.raw_user_meta_data->>'full_name'), ''),
      split_part(new.email, '@', 1)
    ),
    new.email,
    (new.raw_user_meta_data->>'experience_level')::public.athlete_level,
    (new.raw_user_meta_data->>'primary_goal')::public.athlete_goal
  );
  return new;
end;
$$ language plpgsql security definer set search_path = public, pg_temp;
