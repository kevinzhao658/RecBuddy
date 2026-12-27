import { describe, it, expect, beforeAll } from 'vitest'
import type { SupabaseClient } from '@supabase/supabase-js'
import { admin, createAndSignIn } from './helpers'
import { LIMITS, MAX_STEPS } from '../../apps/coach-web/src/lib/limits'

type Person = { id: string; client: SupabaseClient }
let dani: Person, maya: Person
const x = (n: number) => 'x'.repeat(n)

const save = (over: object, day = '2027-01-04', id: string | null = null) => dani.client.rpc('save_workout', {
  p_athlete_id: maya.id, p_days: [day], p_workout_id: id,
  p_fields: { type: 'easy', title: 'Easy Run', dist: 3, pace: '9:00/mi', est_minutes: 27, dur: null, note: null, sets: [], ...over } })

beforeAll(async () => {
  dani = await createAndSignIn({ role: 'coach', name: 'Dani', title: 'Head Coach' })
  maya = await createAndSignIn({ role: 'athlete', name: 'Maya' })
  await admin().from('coach_athlete').insert({ coach_id: dani.id, athlete_id: maya.id, relationship: 'head', permission: 'admin' })
})

describe('new text', () => {
  it.each([
    ['workout title', LIMITS.workoutTitle, (n: number) => save({ title: x(n) }), 'Titles can have up to 30 characters.'],
    ['workout note', LIMITS.note, (n: number) => save({ note: x(n) }), 'Notes can have up to 1000 characters.'],
    ['step name', LIMITS.stepName, (n: number) => save({ sets: [[x(n), '']] }), 'Step names can have up to 40 characters.'],
    ['step details', LIMITS.stepDetail, (n: number) => save({ sets: [['Warm up', x(n)]] }), 'Step details can have up to 100 characters.'],
    ['library title', LIMITS.workoutTitle, (n: number) => dani.client.from('library_workouts').insert({ coach_id: dani.id, type: 'easy', title: x(n), custom: true }), 'Titles can have up to 30 characters.'],
    ['race name', LIMITS.raceName, (n: number) => maya.client.rpc('update_my_goal', { p_goal_race: x(n), p_goal_distance: '13.1 mi', p_goal_date: '2027-06-01', p_goal_time: '1:48:00' }), 'Race names can have up to 40 characters.'],
    ['invite race', LIMITS.raceName, (n: number) => dani.client.rpc('create_invite', { p_athlete_name: 'Jo', p_goal_race: x(n) }), 'Race names can have up to 40 characters.'],
    ['invited name', LIMITS.personName, (n: number) => dani.client.rpc('create_invite', { p_athlete_name: x(n) }), 'Names can have up to 50 characters.'],
    ['own name', LIMITS.personName, (n: number) => maya.client.from('profiles').update({ name: x(n) }).eq('id', maya.id), 'Names can have up to 50 characters.'],
  ] as const)('%s stops at its limit', async (_name, max, write, message) => {
    expect((await write(max)).error).toBeNull()
    expect((await write(max + 1)).error?.message).toBe(message)
  })

  it('counts an accented letter or emoji as one character', async () => {
    expect((await save({ title: 'é'.repeat(29) + '🎉' })).error).toBeNull()
  })

  it('caps the number of steps', async () => {
    const steps = (n: number) => Array.from({ length: n }, () => ['Hill', '1 min'])
    expect((await save({ sets: steps(MAX_STEPS) })).error).toBeNull()
    expect((await save({ sets: steps(MAX_STEPS + 1) })).error?.message).toBe('A workout can have up to 30 steps.')
  })

  it('messages and chat names stop at their limits', async () => {
    const { data: thread } = await dani.client.rpc('team_thread_id', { p_athlete: maya.id })
    const send = (n: number) => maya.client.from('messages').insert({ thread_id: thread, from_user_id: maya.id, kind: 'text', body: x(n) })
    expect((await send(LIMITS.message)).error).toBeNull()
    expect((await send(LIMITS.message + 1)).error?.message).toBe('Messages can have up to 4000 characters.')
    const rename = (n: number) => maya.client.rpc('rename_conversation', { p_thread: thread, p_title: x(n) })
    expect((await rename(LIMITS.chatName)).error).toBeNull()
    expect((await rename(LIMITS.chatName + 1)).error?.message).toBe('Chat names can have up to 40 characters.')
  })
})

describe('text saved before there were limits', () => {
  it('can still be marked done and moved, and must fit once it is changed', async () => {
    const { data } = await save({}, '2027-01-05')
    const id = (data as any[])[0].id
    const long = x(60)
    // The service role skips the limits, which stands in for older rows.
    expect((await admin().from('workouts').update({ title: long }).eq('id', id)).error).toBeNull()
    expect((await dani.client.from('workouts').update({ date: '2027-01-06' }).eq('id', id)).error).toBeNull()
    expect((await maya.client.rpc('mark_workout_status', { p_workout_id: id, p_status: 'done' })).error).toBeNull()
    expect((await admin().from('workouts').select('title,status').eq('id', id).single()).data).toEqual({ title: long, status: 'done' })
  })
})

describe('copying older text', () => {
  const long = x(61), steps = [[x(45), x(120)]]
  beforeAll(async () => {
    const { data } = await save({}, '2027-02-01')
    await admin().from('workouts').update({ title: long, sets: steps }).eq('id', (data as any[])[0].id)
    await admin().from('library_workouts').insert({ coach_id: dani.id, type: 'easy', title: x(62), custom: true })
  })
  it('a copy of a workout this athlete already has goes through', async () => {
    expect((await save({ title: long, sets: steps }, '2027-02-08')).error).toBeNull()
  })
  it('so does one from the coach\'s own library', async () => {
    expect((await save({ title: x(62) }, '2027-02-09')).error).toBeNull()
  })
  it('text that isn\'t a copy still has to fit', async () => {
    expect((await save({ title: x(63) }, '2027-02-10')).error?.message).toBe('Titles can have up to 30 characters.')
    expect((await save({ sets: [[x(46), '']] }, '2027-02-10')).error?.message).toBe('Step names can have up to 40 characters.')
  })
})

describe('signing up', () => {
  it('shortens a very long name instead of failing', async () => {
    const p = await createAndSignIn({ role: 'athlete', name: x(80) })
    expect((await admin().from('profiles').select('name').eq('id', p.id).single()).data!.name).toBe(x(50))
  })
})
