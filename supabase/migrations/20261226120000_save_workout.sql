-- Save one workout form to any number of days, all or nothing.
--
-- SECURITY INVOKER on purpose: row-level security (can_edit_workout) stays the
-- only place that decides who may change what.
create function save_workout(p_athlete_id uuid, p_days date[], p_fields jsonb, p_workout_id uuid default null)
returns setof workouts
language plpgsql security invoker set search_path = public, pg_temp as $$
declare
  v_days   date[];
  v_plan   uuid;
  v_from   date;
  v_keep   date;
  v_type   workout_type := (p_fields->>'type')::workout_type;
  v_title  text := btrim(p_fields->>'title');
  v_status workout_status := case when p_fields->>'type' = 'rest' then 'rest' else 'planned' end;
begin
  select array_agg(distinct d order by d) into v_days from unnest(p_days) d where d is not null;
  if coalesce(array_length(v_days, 1), 0) = 0 then raise exception 'choose at least one day'; end if;
  if array_length(v_days, 1) > 62 then raise exception 'choose 62 days or fewer'; end if;
  if v_type is null then raise exception 'choose a workout type'; end if;
  if coalesce(v_title, '') = '' then raise exception 'add a title'; end if;

  if p_workout_id is not null then
    select date into v_from from workouts where id = p_workout_id and athlete_id = p_athlete_id;
    v_keep := case when v_from = any (v_days) then v_from else v_days[1] end;
    return query
      update workouts set
        date = v_keep, type = v_type, title = v_title, status = v_status,
        dist = (p_fields->>'dist')::numeric, pace = p_fields->>'pace',
        est_minutes = (p_fields->>'est_minutes')::int, dur = (p_fields->>'dur')::int,
        note = p_fields->>'note', sets = coalesce(p_fields->'sets', '[]'::jsonb)
      where id = p_workout_id and athlete_id = p_athlete_id
      returning *;
    -- Row-level security hides a refused update instead of raising.
    if not found then raise exception 'you can''t change this workout'; end if;
    v_days := array_remove(v_days, v_keep);
    if array_length(v_days, 1) is null then return; end if;
  end if;

  v_plan := ensure_plan(p_athlete_id);
  return query
    insert into workouts (plan_id, athlete_id, date, type, title, status, dist, pace, est_minutes, dur, note, sets)
    select v_plan, p_athlete_id, d, v_type, v_title, v_status,
           (p_fields->>'dist')::numeric, p_fields->>'pace', (p_fields->>'est_minutes')::int,
           (p_fields->>'dur')::int, p_fields->>'note', coalesce(p_fields->'sets', '[]'::jsonb)
    from unnest(v_days) d
    returning *;
end;
$$;
revoke all on function save_workout(uuid, date[], jsonb, uuid) from public, anon;
grant execute on function save_workout(uuid, date[], jsonb, uuid) to authenticated;
