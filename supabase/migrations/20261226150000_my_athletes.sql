/** The Athletes tab in one query: everyone this coach is linked to (except
 *  themselves), their race, and whether they've written something unread. */
create function my_athletes()
returns table (athlete_id uuid, name text, initials text, avatar_url text,
               relationship team_role, permission coach_permission,
               goal_race text, goal_date date, start_date date, plan_week int, plan_weeks int, unread boolean)
language sql stable security definer set search_path = public, pg_temp as $$
  with waiting as (
    -- Team chat: one shared read mark. Only the athlete's own messages count.
    select t.athlete_id as id
      from my_team_threads() t join messages m on m.thread_id = t.id
     where m.read = false and m.from_user_id = t.athlete_id and t.athlete_id <> auth.uid()
    union
    -- One-to-one chats: my own read time.
    select m.from_user_id
      from thread_members me
      join message_threads t on t.id = me.thread_id and t.kind = 'chat'
      join messages m on m.thread_id = t.id
     where me.user_id = auth.uid() and me.status in ('active', 'readonly') and me.hidden_at is null
       and m.from_user_id <> auth.uid()
       and m.created_at > coalesce(me.last_read_at, me.joined_at)
       and (select count(*) from thread_members x where x.thread_id = t.id and x.status in ('active', 'readonly')) = 2
  )
  select p.id, p.name, p.initials, p.avatar_url, ca.relationship, ca.permission,
         pl.goal_race, pl.goal_date, pl.start_date, pl.plan_week, pl.plan_weeks,
         p.id in (select id from waiting) and not has_blocked(auth.uid(), p.id)
    from coach_athlete ca
    join profiles me on me.id = ca.coach_id and me.is_coach
    join profiles p on p.id = ca.athlete_id
    left join plans pl on pl.athlete_id = p.id
   where ca.coach_id = auth.uid() and ca.athlete_id <> auth.uid()
   order by p.name;
$$;
revoke all on function my_athletes() from public, anon;
grant execute on function my_athletes() to authenticated;
