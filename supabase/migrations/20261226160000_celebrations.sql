-- Coaches celebrate completed workouts with emojis.

create table workout_celebrations (
  id         uuid primary key default gen_random_uuid(),
  workout_id uuid not null references workouts(id) on delete cascade,
  athlete_id uuid not null references profiles(id) on delete cascade,
  coach_id   uuid not null references profiles(id) on delete cascade,
  emoji      text not null check (is_celebration_emoji(emoji)),
  created_at timestamptz not null default clock_timestamp(),
  seen_at    timestamptz,
  unique (workout_id, coach_id, emoji)
);
create index workout_celebrations_unseen on workout_celebrations (athlete_id) where seen_at is null;
create index workout_celebrations_coach on workout_celebrations (coach_id);

alter table workout_celebrations enable row level security;
-- Reads are for the athlete's live updates. Everything else goes through the
-- functions below, so there are no write policies.
create policy celebrations_read on workout_celebrations for select
  using (athlete_id = auth.uid() and not has_blocked(athlete_id, coach_id));
revoke insert, update, delete on workout_celebrations from anon, authenticated;

create trigger block_suspended_writes before insert or update or delete on workout_celebrations
  for each row execute function block_suspended_writes();
alter publication supabase_realtime add table workout_celebrations;

/** Send one emoji. Sending the same one again changes nothing. */
create function celebrate_workout(p_workout_id uuid, p_emoji text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare w workouts;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  -- The lock makes emojis sent at the same moment take turns, so the limit holds.
  select * into w from workouts where id = p_workout_id for update;
  if w.id is null or w.athlete_id = auth.uid() or not is_coach_of(w.athlete_id)
     or has_blocked(w.athlete_id, auth.uid()) then
    raise exception 'only this athlete''s coaches can celebrate their workouts';
  end if;
  if w.status <> 'done' then raise exception 'that workout isn''t done yet'; end if;
  if not is_celebration_emoji(p_emoji) then raise exception 'choose one emoji'; end if;
  if exists (select 1 from workout_celebrations
              where workout_id = w.id and coach_id = auth.uid() and emoji = p_emoji) then return; end if;
  if (select count(*) from workout_celebrations where workout_id = w.id and coach_id = auth.uid()) >= 5 then
    raise exception 'you can send up to five emojis for each workout';
  end if;
  insert into workout_celebrations (workout_id, athlete_id, coach_id, emoji)
  values (w.id, w.athlete_id, auth.uid(), p_emoji);
end;
$$;

/** What the athlete and their coaches see on a completed workout. */
create function workout_celebrations_for(p_workout_id uuid)
returns table (emoji text, coach_id uuid, coach_name text, created_at timestamptz)
language sql stable security definer set search_path = public, pg_temp as $$
  select c.emoji, c.coach_id, p.name, c.created_at
    from workout_celebrations c
    join workouts w on w.id = c.workout_id and w.status = 'done'
    join profiles p on p.id = c.coach_id
   where c.workout_id = p_workout_id
     and (c.athlete_id = auth.uid() or is_coach_of(c.athlete_id))
     and not exists (select 1 from user_blocks b where b.blocker_id = c.athlete_id and b.blocked_id = c.coach_id)
   order by c.created_at, c.id;
$$;

create function my_unseen_celebrations()
returns table (id uuid, workout_id uuid, emoji text)
language sql stable security definer set search_path = public, pg_temp as $$
  select c.id, c.workout_id, c.emoji
    from workout_celebrations c
    join workouts w on w.id = c.workout_id and w.status = 'done'
   where c.athlete_id = auth.uid() and c.seen_at is null
     and not has_blocked(c.athlete_id, c.coach_id)
   order by c.created_at, c.id;
$$;

create function mark_celebrations_seen(p_ids uuid[])
returns void language sql security definer set search_path = public, pg_temp as $$
  update workout_celebrations set seen_at = now()
   where id = any(p_ids) and athlete_id = auth.uid() and seen_at is null;
$$;

revoke all on function celebrate_workout(uuid, text), workout_celebrations_for(uuid),
  my_unseen_celebrations(), mark_celebrations_seen(uuid[]) from public, anon;
grant execute on function celebrate_workout(uuid, text), workout_celebrations_for(uuid),
  my_unseen_celebrations(), mark_celebrations_seen(uuid[]) to authenticated;
