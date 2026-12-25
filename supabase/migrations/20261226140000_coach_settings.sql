-- Limits on coach_settings. (The table is created with the workout rules.)

/** Exactly one emoji. Coaches can celebrate with any of them, and the value
 *  goes into a push notification, so words and symbols must not get through. */
create function is_celebration_emoji(p text) returns boolean
language sql immutable set search_path = public, pg_temp as $$
  select coalesce(octet_length(p) <= 40 and p ~ (
    '^(?:'
    || '[\U0001F1E6-\U0001F1FF]{2}'                                         -- country flags
    || '|[0-9#*]\uFE0F?\u20E3'                                              -- keycaps
    || '|\U0001F3F4[\U000E0030-\U000E007A]{3,6}\U000E007F'                  -- regional flags
    || '|' || u.unit || '(?:\u200D' || u.unit || ')*'                       -- everything else, joined or not
    || ')$'), false)
  from (select '[\u00A9\u00AE\u203C\u2049\u2122\u2139\u2194-\u21AA\u231A-\u23FF\u24C2\u25AA-\u27BF\u2934\u2935'
            || '\u2B05-\u2B55\u3030\u303D\u3297\u3299\U0001F004\U0001F0CF\U0001F170-\U0001F19A'
            || '\U0001F201-\U0001F251\U0001F300-\U0001FAFF]\uFE0F?[\U0001F3FB-\U0001F3FF]?' as unit) u;
$$;

create function valid_celebration_emojis(p text[]) returns boolean
language sql immutable set search_path = public, pg_temp as $$
  select coalesce(array_ndims(p) = 1 and cardinality(p) between 1 and 4
     and (select bool_and(is_celebration_emoji(e)) and count(distinct e) = count(*) from unnest(p) e), false);
$$;
revoke all on function is_celebration_emoji(text), valid_celebration_emojis(text[]) from public, anon;
grant execute on function is_celebration_emoji(text), valid_celebration_emojis(text[]) to authenticated, service_role;

alter table coach_settings
  add constraint coach_settings_emojis check (valid_celebration_emojis(celebration_emojis)),
  add constraint coach_settings_window check (race_window_weeks between 1 and 4);   -- null means never
