import { createClient } from 'jsr:@supabase/supabase-js@2'
import { push } from '../notify-message/apns.ts'
import { celebrationAlert, isFirstCelebration } from '../notify-message/recipients.ts'

// Database Webhook on workout_celebrations INSERT (dashboard-configured, same
// x-webhook-secret as notify-message). Tells the athlete "🎉 Dani celebrated
// your Tempo Run", once per coach and workout.
Deno.serve(async (req) => {
  if (req.headers.get('x-webhook-secret') !== Deno.env.get('WEBHOOK_SECRET')) {
    return new Response('forbidden', { status: 403 })
  }
  let record: { id?: string; workout_id?: string; athlete_id?: string; coach_id?: string; emoji?: string }
  try {
    ;({ record } = await req.json())
  } catch {
    return new Response('bad request', { status: 400 })
  }
  if (!record?.id || !record.workout_id || !record.athlete_id || !record.coach_id || !record.emoji) {
    return new Response('no record', { status: 400 })
  }

  const supa = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!)

  // Lookup failures retry (5xx) rather than fail open.
  const { data: first, error: fErr } = await supa.from('workout_celebrations').select('id')
    .eq('workout_id', record.workout_id).eq('coach_id', record.coach_id)
    .order('created_at').order('id').limit(1).maybeSingle()
  if (fErr) { console.error('first query', fErr); return new Response('retry', { status: 500 }) }
  if (!isFirstCelebration({ id: record.id }, first?.id ?? null)) return new Response('skip')

  const { data: workout, error: wErr } = await supa.from('workouts').select('title, status').eq('id', record.workout_id).maybeSingle()
  if (wErr) { console.error('workout query', wErr); return new Response('retry', { status: 500 }) }
  if (workout?.status !== 'done') return new Response('skip')

  const { data: block, error: bErr } = await supa.from('user_blocks').select('blocker_id')
    .eq('blocker_id', record.athlete_id).eq('blocked_id', record.coach_id).maybeSingle()
  if (bErr) { console.error('block query', bErr); return new Response('retry', { status: 500 }) }
  if (block) return new Response('skip')

  const { data: coach } = await supa.from('profiles').select('name').eq('id', record.coach_id).maybeSingle()
  const alert = celebrationAlert(coach?.name ?? 'Coach', record.emoji, workout.title)

  const { data: tokens, error: tErr } = await supa.from('device_tokens').select('token, env').eq('user_id', record.athlete_id)
  if (tErr) { console.error('token query', tErr); return new Response('retry', { status: 500 }) }
  for (const t of tokens ?? []) {
    try {
      if (await push(t.token, t.env, alert, null, null, { workout_id: record.workout_id }) === 'gone') {
        await supa.from('device_tokens').delete().eq('user_id', record.athlete_id).eq('token', t.token)
      }
    } catch (e) {
      console.error('push failed for token', t.token.slice(0, 8), e)
    }
  }
  return new Response('ok')
})
