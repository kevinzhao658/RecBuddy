-- Who runs an athlete's team. The head coach controls roles. The head coach
-- and the athlete control access. The athlete can always remove anyone.

-- One head coach per athlete.
create unique index coach_athlete_one_head on coach_athlete (athlete_id) where relationship = 'head';

-- Links change only through the functions below, invites, and requests.
drop policy if exists team_insert on coach_athlete;
drop policy if exists team_update on coach_athlete;
drop policy if exists team_delete on coach_athlete;
create policy team_delete on coach_athlete for delete
  using (athlete_id = auth.uid() or coach_id = auth.uid() or is_head_coach_of(athlete_id));

create or replace function set_coach_permission(p_coach_id uuid, p_athlete_id uuid, p_permission text)
returns void language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null or not (p_athlete_id = auth.uid() or is_head_coach_of(p_athlete_id)) then
    raise exception 'only the athlete or their head coach can change access';
  end if;
  if p_permission is null or p_permission not in ('read', 'edit', 'admin') then raise exception 'invalid permission'; end if;
  update coach_athlete set permission = p_permission::coach_permission
    where coach_id = p_coach_id and athlete_id = p_athlete_id;
  if not found then raise exception 'that coach is not on this athlete''s team'; end if;
end;
$$;

/** Name a new head coach. The old one stays on as an assistant with Admin. */
create function set_coach_role(p_coach_id uuid, p_athlete_id uuid, p_role text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare v_head uuid; v_now team_role;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if p_role is null or p_role not in ('head', 'assistant') then raise exception 'invalid role'; end if;
  -- Lock the team, so two changes at once can't both name a head coach.
  perform 1 from coach_athlete where athlete_id = p_athlete_id order by coach_id for update;
  select coach_id into v_head from coach_athlete where athlete_id = p_athlete_id and relationship = 'head';
  if not (is_head_coach_of(p_athlete_id) or (v_head is null and p_athlete_id = auth.uid())) then
    raise exception 'only the head coach can change roles';
  end if;
  select relationship into v_now from coach_athlete where coach_id = p_coach_id and athlete_id = p_athlete_id;
  if v_now is null then raise exception 'that coach is not on this athlete''s team'; end if;
  if v_now::text = p_role then return; end if;
  if p_role = 'assistant' then raise exception 'choose a new head coach instead'; end if;

  update coach_athlete set relationship = 'assistant', permission = 'admin'
   where athlete_id = p_athlete_id and relationship = 'head';
  update coach_athlete set relationship = 'head', permission = 'admin'
   where athlete_id = p_athlete_id and coach_id = p_coach_id;
end;
$$;

/** The athlete decides, coach by coach, who may change workouts they added. */
create function set_coach_can_edit_mine(p_coach_id uuid, p_allowed boolean)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update coach_athlete set can_edit_athlete_workouts = coalesce(p_allowed, false)
   where coach_id = p_coach_id and athlete_id = auth.uid();
  if not found then raise exception 'that coach is not on your team'; end if;
end;
$$;

drop function get_team(uuid);
create function get_team(p_athlete_id uuid)
returns table (coach_id uuid, relationship team_role, permission coach_permission, name text, title coach_title,
               initials text, avatar_url text, can_edit_athlete_workouts boolean)
language sql stable security definer set search_path = public, pg_temp
as $$
  select ca.coach_id, ca.relationship, ca.permission, p.name, p.title, p.initials, p.avatar_url,
         ca.can_edit_athlete_workouts
  from coach_athlete ca
  join profiles p on p.id = ca.coach_id
  where ca.athlete_id = p_athlete_id
    and (is_coach_of(p_athlete_id) or p_athlete_id = auth.uid())
  order by ca.relationship, p.name;
$$;

revoke all on function set_coach_role(uuid, uuid, text), set_coach_can_edit_mine(uuid, boolean), get_team(uuid) from public, anon;
grant execute on function set_coach_role(uuid, uuid, text), set_coach_can_edit_mine(uuid, boolean), get_team(uuid) to authenticated;
