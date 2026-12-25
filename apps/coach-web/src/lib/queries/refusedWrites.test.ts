import { describe, it, expect, beforeAll } from 'vitest'
import { createClient, type SupabaseClient } from '@supabase/supabase-js'
import { admin, makeCoach } from '../../test/helpers'
import { fetchWeek, saveWorkout, moveWorkout, deleteWorkout, type WorkoutDraft } from './plan'
import { removeAssistant } from './team'

const URL = process.env.SUPABASE_URL!, ANON = process.env.SUPABASE_ANON_KEY!
const REFUSED = "You can't change this workout. Ask the person who planned it."
const draft: WorkoutDraft = { type: 'easy', title: 'Mine', dist: 3, pace: '9:00/mi', est_minutes: null, dur: null, note: '', sets: [] }

// The database refuses by changing no rows, without an error. The app must
// not report that as saved.
describe('a refused change', () => {
  let coach: SupabaseClient, athlete: SupabaseClient, coachId: string, athleteId: string, own: string
  beforeAll(async () => {
    const c = await makeCoach(); coachId = c.id
    coach = createClient(URL, ANON, { auth: { persistSession: false } })
    await coach.auth.signInWithPassword({ email: c.email, password: c.password })
    const { data: code } = await coach.rpc('create_invite', { p_athlete_name: 'Maya' })
    const email = `refused-${c.id}@test.recbuddy.app`
    const { data: u } = await admin().auth.admin.createUser({ email, password: 'pw1234', email_confirm: true, user_metadata: { name: 'Maya' } })
    athleteId = u.user!.id
    athlete = createClient(URL, ANON, { auth: { persistSession: false } })
    await athlete.auth.signInWithPassword({ email, password: 'pw1234' })
    await athlete.rpc('redeem_invite', { p_code: code })
    await saveWorkout(athlete, athleteId, '2026-09-07', draft)
    own = (await admin().from('workouts').select('id').eq('athlete_id', athleteId).single()).data!.id
  })

  it('throws for a save, a move, and a delete, and changes nothing', async () => {
    await expect(saveWorkout(coach, athleteId, '2026-09-07', { ...draft, title: 'Changed' }, own)).rejects.toThrow(REFUSED)
    await expect(moveWorkout(coach, own, '2026-09-09')).rejects.toThrow(REFUSED)
    await expect(deleteWorkout(coach, own)).rejects.toThrow(REFUSED)
    const { data } = await admin().from('workouts').select('date, title').eq('id', own).single()
    expect(data).toEqual({ date: '2026-09-07', title: 'Mine' })
  })

  it('the week says who made each workout and whether I can change it', async () => {
    await saveWorkout(coach, athleteId, '2026-09-08', { ...draft, title: 'Planned' })
    const [mon, tue] = await fetchWeek(coach, athleteId, '2026-09-07')
    expect(mon[0]).toMatchObject({ can_edit_workout: false, created_by_coach: false, created_by_name: 'Maya' })
    expect(tue[0]).toMatchObject({ can_edit_workout: true, created_by_coach: true })
    expect(tue[0].created_by_name).toBeTruthy()
  })

  it('throws when a coach who is not the head tries to remove another', async () => {
    const [marcus, lena] = await Promise.all([makeCoach(), makeCoach()])
    await admin().from('coach_athlete').insert([marcus, lena].map((c) => (
      { coach_id: c.id, athlete_id: athleteId, relationship: 'assistant', permission: 'admin' })))
    const m = createClient(URL, ANON, { auth: { persistSession: false } })
    await m.auth.signInWithPassword({ email: marcus.email, password: marcus.password })
    await expect(removeAssistant(m, { coachId: lena.id, athleteId })).rejects.toThrow('Only the head coach can remove a coach.')
    await expect(removeAssistant(coach, { coachId: lena.id, athleteId })).resolves.toBeUndefined()
    expect(coachId).toBeTruthy()
  })
})
