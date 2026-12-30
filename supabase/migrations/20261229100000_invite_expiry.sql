-- Invite codes last 14 days. redeem_invite and resolve_invite already refuse
-- expired ones; until now nothing set a date.

-- Codes already out there get 14 days from this release, so none stops without warning.
update invites set expires_at = now() + interval '14 days' where expires_at is null;

alter table invites
  alter column expires_at set default now() + interval '14 days',
  alter column expires_at set not null;

CREATE OR REPLACE FUNCTION public.create_invite(p_athlete_name text, p_goal_race text DEFAULT NULL::text, p_goal_distance text DEFAULT NULL::text, p_goal_date date DEFAULT NULL::date, p_goal_time text DEFAULT NULL::text, p_start_date date DEFAULT NULL::date)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_code text;
  v_byte int;
begin
  if not exists (select 1 from profiles where id = auth.uid() and is_coach) then
    raise exception 'only coaches can create invites';
  end if;
  -- Clear out this coach's long-dead codes. Recent ones stay, so someone who
  -- enters one is told it expired rather than that it never existed.
  delete from invites
   where coach_id = auth.uid() and consumed_at is null and expires_at < now() - interval '30 days';
  for attempt in 1..10 loop
    v_code := '';
    while length(v_code) < 8 loop
      v_byte := get_byte(extensions.gen_random_bytes(1), 0);
      if v_byte < 248 then
        v_code := v_code || substr(alphabet, 1 + (v_byte % 31), 1);
      end if;
    end loop;
    begin
      insert into invites (code, coach_id, athlete_name, goal_race, goal_distance, goal_date, goal_time, goal_start_date)
      values (v_code, auth.uid(), p_athlete_name, p_goal_race, p_goal_distance, p_goal_date, p_goal_time, p_start_date);
      return v_code;
    exception when unique_violation then
      -- code collided; retry
    end;
  end loop;
  raise exception 'could not generate a unique invite code';
end;
$function$;
