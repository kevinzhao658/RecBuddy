import { describe, it, expect, beforeAll } from 'vitest'
import type { SupabaseClient } from '@supabase/supabase-js'
import { admin, createAndSignIn } from './helpers'

type Person = { id: string; client: SupabaseClient; plan: string }
let maya: Person, jonah: Person

const person = async (name: string): Promise<Person> => {
  const p = await createAndSignIn({ role: 'athlete', name })
  return { ...p, plan: (await p.client.rpc('ensure_plan', { p_athlete_id: p.id })).data as string }
}
const workout = (over: object) =>
  maya.client.from('workouts').insert({ plan_id: maya.plan, athlete_id: maya.id, date: '2027-01-04', type: 'easy', title: 'Easy Run', ...over })
const log = (over: object) =>
  maya.client.from('workout_actuals').insert({ athlete_id: maya.id, dist: 3, source: 'manual', activity: 'run', ...over })

beforeAll(async () => { maya = await person('Maya'); jonah = await person('Jonah') })

describe('impossible numbers are refused', () => {
  it.each([{ dist: -1 }, { est_minutes: -5 }, { dur: -5 }, { est_minutes: 10081 }])('workout %o', async (bad) => {
    expect((await workout(bad)).error?.code).toBe('23514')
  })
  it.each([{ dist: -5 }, { hr: 9000 }, { hr: 0 }])('logged run %o', async (bad) => {
    expect((await log(bad)).error?.code).toBe('23514')
  })
  it('real ones are not, including zero for a workout without a distance', async () => {
    expect((await workout({ dist: 0, est_minutes: 0, dur: 45 })).error).toBeNull()
    expect((await log({ dist: 100, hr: 212 })).error).toBeNull()
  })
})

describe('a workout belongs to its own athlete\'s plan', () => {
  it('cannot be put on someone else\'s', async () => {
    expect((await workout({ plan_id: jonah.plan })).error?.code).toBe('23503')
  })
  it('still goes away with its plan', async () => {
    const leo = await person('Leo')
    await admin().from('workouts').insert({ plan_id: leo.plan, athlete_id: leo.id, date: '2027-01-04', type: 'easy', title: 'Easy Run' })
    expect((await admin().from('plans').delete().eq('id', leo.plan)).error).toBeNull()
    expect((await admin().from('workouts').select('id').eq('athlete_id', leo.id)).data).toEqual([])
  })
})

describe('short text stops at 20 characters', () => {
  const long = 'x'.repeat(21)
  it.each([
    ['workout pace', () => workout({ pace: long }), 'Paces'],
    ['logged pace', () => log({ pace: long }), 'Paces'],
    ['logged time', () => log({ time: long }), 'Times'],
    ['goal time', () => maya.client.rpc('update_my_goal', { p_goal_race: 'Half', p_goal_distance: '13.1 mi', p_goal_date: '2027-06-01', p_goal_time: long }), 'Goal times'],
  ] as const)('%s', async (_n, write, what) => {
    expect((await write()).error?.message).toBe(`${what} can have up to 20 characters.`)
  })
})
