-- Someone who only coaches can ask for a coach too, as an invite code already allows.
CREATE OR REPLACE FUNCTION public.request_coach(p_coach_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_existing link_requests;
begin
  -- The lock makes requests sent at the same moment take turns, so the limit holds.
  perform 1 from profiles where id = auth.uid() and suspended_at is null for update;
  if not found then raise exception 'this account can''t ask a coach'; end if;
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
  -- A coach who asks for a coach of their own is an athlete too.
  update profiles set is_athlete = true where id = auth.uid() and not is_athlete;
  insert into link_requests (coach_id, athlete_id, relationship, requested_by, approver_id)
  values (p_coach_id, auth.uid(),
          case when exists (select 1 from coach_athlete where athlete_id = auth.uid() and relationship = 'head')
               then 'assistant'::team_role else 'head'::team_role end,
          auth.uid(), p_coach_id)
  on conflict (coach_id, athlete_id) do update
    set relationship = excluded.relationship, requested_by = excluded.requested_by,
        approver_id = excluded.approver_id, created_at = now();
end;
$function$;
