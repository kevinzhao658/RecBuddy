-- Athletes can find a coach by name or organization and ask them. Nothing is shared until the
-- coach accepts. Also: what a coach coaches, and more goals at sign-up.

alter type athlete_goal add value if not exists 'faster';
alter type athlete_goal add value if not exists 'consistent';
alter type athlete_goal add value if not exists 'triathlon';
alter type athlete_goal add value if not exists 'fun';

-- Each specialty at most once.
create function valid_specialties(p text[]) returns boolean
language sql immutable set search_path = public, pg_temp as $$
  select p <@ array['running','biking','swimming','strength','physio','other']
     and cardinality(p) = (select count(distinct s) from unnest(p) s);
$$;

-- Off for everyone who already coaches: they never agreed to be listed.
alter table profiles
  add column specialties text[] not null default '{}' check (valid_specialties(specialties)),
  -- A team, club, or gym, so athletes can search for it.
  add column organization text check (char_length(organization) between 1 and 50),
  add column bio text check (char_length(bio) between 1 and 300),
  add column website text check (char_length(website) <= 200 and website ~* '^https?://[^\s/]+\.[^\s]+$'),
  add column listed_to_athletes boolean not null default false;

-- Strangers can read these, so they follow the same rule as messages.
create function profiles_language_filter() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if contains_blocked_term(concat_ws(' ', new.organization, new.bio, new.website)) then
    raise exception 'Your profile contains language that isn''t allowed.' using errcode = 'check_violation';
  end if;
  return new;
end;
$$;
create trigger profiles_language_filter before insert or update of organization, bio, website on profiles
  for each row execute function profiles_language_filter();

create function find_coaches(p_query text)
returns table (id uuid, name text, initials text, avatar_url text, organization text, bio text, website text, specialties text[], request_id uuid, connected boolean)
language sql stable security definer set search_path = public, pg_temp as $$
  select p.id, p.name, p.initials, p.avatar_url, p.organization, p.bio, p.website, p.specialties,
         -- My waiting request, so I can take it back.
         (select r.id from link_requests r
           where r.coach_id = p.id and r.athlete_id = auth.uid() and r.requested_by = auth.uid()),
         exists (select 1 from coach_athlete ca where ca.coach_id = p.id and ca.athlete_id = auth.uid())
  from profiles p
  where auth.uid() is not null
    and p.is_coach and p.listed_to_athletes and p.suspended_at is null
    and p.id <> auth.uid()
    and length(trim(p_query)) >= 2
    and (strpos(lower(p.name), lower(trim(p_query))) > 0
         or strpos(lower(p.organization), lower(trim(p_query))) > 0)
    and not link_blocked(p.id, auth.uid())
  order by p.name
  limit 20;
$$;

create function request_coach(p_coach_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_existing link_requests;
begin
  -- The lock makes requests sent at the same moment take turns, so the limit holds.
  perform 1 from profiles where id = auth.uid() and is_athlete and suspended_at is null for update;
  if not found then raise exception 'only athletes can ask a coach'; end if;
  if p_coach_id = auth.uid() or not exists (
    select 1 from profiles where id = p_coach_id and is_coach and listed_to_athletes and suspended_at is null
  ) or link_blocked(p_coach_id, auth.uid()) then
    raise exception 'that coach isn''t taking requests';
  end if;
  if exists (select 1 from coach_athlete where coach_id = p_coach_id and athlete_id = auth.uid()) then
    raise exception 'you''re already connected to this coach';
  end if;
  select * into v_existing from link_requests where coach_id = p_coach_id and athlete_id = auth.uid();
  if v_existing.requested_by = auth.uid() then return; end if;
  if v_existing.approver_id = auth.uid() then
    raise exception 'this coach already asked to coach you. Accept their request in Settings, under Coaches.';
  end if;
  if (select count(*) from link_requests where requested_by = auth.uid() and athlete_id = auth.uid()) >= 10 then
    raise exception 'you can have up to 10 requests waiting';
  end if;
  insert into link_requests (coach_id, athlete_id, relationship, requested_by, approver_id)
  values (p_coach_id, auth.uid(),
          case when exists (select 1 from coach_athlete where athlete_id = auth.uid() and relationship = 'head')
               then 'assistant'::team_role else 'head'::team_role end,
          auth.uid(), p_coach_id)
  on conflict (coach_id, athlete_id) do update
    set relationship = excluded.relationship, requested_by = excluded.requested_by,
        approver_id = excluded.approver_id, created_at = now();
end;
$$;

-- A head coach needs the athlete's word: they approve the request, or they sent it.
alter table link_requests
  drop constraint link_requests_head_needs_athlete,
  add constraint link_requests_head_needs_athlete
    check (relationship = 'assistant' or approver_id = athlete_id or requested_by = athlete_id);

-- An athlete's own request stays live while the person they asked still coaches.
create or replace function link_request_live(r link_requests) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select not link_blocked(r.coach_id, r.athlete_id)
     and (r.approver_id = r.athlete_id
          or (r.requested_by = r.athlete_id and exists (select 1 from profiles where id = r.coach_id and is_coach))
          or exists (select 1 from coach_athlete ca join profiles p on p.id = ca.coach_id
                     where ca.athlete_id = r.athlete_id and ca.coach_id = r.requested_by
                       and ca.permission = 'admin' and p.is_coach));
$$;

-- New kind 'athlete_ask', and who's asking. Older apps ignore kinds they don't know.
drop function my_link_requests();
create function my_link_requests()
returns table (id uuid, kind text, coach_id uuid, athlete_id uuid, relationship team_role, requester_name text,
               athlete_name text, created_at timestamptz, requester_initials text, requester_avatar_url text)
language sql stable security definer set search_path = public, pg_temp as $$
  select r.id,
         case when r.approver_id = r.athlete_id then 'athlete'
              when r.requested_by = r.athlete_id then 'athlete_ask'
              else 'co_coach' end,
         r.coach_id, r.athlete_id, r.relationship, q.name, a.name, r.created_at, q.initials, q.avatar_url
  from link_requests r
  join profiles q on q.id = r.requested_by
  join profiles a on a.id = r.athlete_id
  where r.approver_id = auth.uid() and link_request_live(r)
  order by r.created_at desc;
$$;

create or replace function respond_link_request(p_id uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r link_requests;
begin
  select * into r from link_requests where id = p_id and approver_id = auth.uid();
  if r.id is null then raise exception 'request not found'; end if;
  delete from link_requests where id = r.id;
  if not p_accept then return; end if;
  if not link_request_live(r) then raise exception 'this request is no longer valid'; end if;
  if r.relationship = 'head' and exists (
    select 1 from coach_athlete where athlete_id = r.athlete_id and relationship = 'head' and coach_id <> r.coach_id
  ) then
    -- The athlete asked several coaches and another one accepted first.
    if r.requested_by = r.athlete_id then r.relationship := 'assistant';
    else raise exception 'you already have a head coach — ask them to add this coach as a co-coach'; end if;
  end if;
  insert into coach_athlete (coach_id, athlete_id, relationship, permission)
  values (r.coach_id, r.athlete_id, r.relationship, link_permission(r.relationship))
  on conflict (coach_id, athlete_id) do nothing;
end;
$$;

-- Coaches use this to add a co-coach. It returns unlisted coaches, so only for them.
create or replace function search_coaches(p_query text)
returns table (id uuid, name text, title coach_title, initials text, avatar_url text)
language sql stable security definer set search_path = public, pg_temp as $$
  select p.id, p.name, p.title, p.initials, p.avatar_url
  from profiles p
  where exists (select 1 from profiles c where c.id = auth.uid() and c.is_coach)
    and p.is_coach
    and (p.name ilike '%' || p_query || '%' or lower(p.email) = lower(trim(p_query)))
  order by p.name
  limit 20;
$$;

revoke all on function find_coaches(text), request_coach(uuid), my_link_requests() from public, anon;
grant execute on function find_coaches(text), request_coach(uuid), my_link_requests() to authenticated;
