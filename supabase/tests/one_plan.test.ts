import { describe, it, expect, beforeAll } from 'vitest'
import type { SupabaseClient } from '@supabase/supabase-js'
import { admin, createAndSignIn, resetRateLimits } from './helpers'

// Each athlete has exactly one plan: the record holding their race.

type Person = { id: string; client: SupabaseClient }
const athlete = (name = 'Ath'): Promise<Person> => createAndSignIn({ role: 'athlete', name })
const coach = (name = 'Coach'): Promise<Person> => createAndSignIn({ role: 'coach', name, title: 'Head Coach' })
const link = async (c: Person, a: Person, relationship: string, permission: string) => {
  const { error } = await admin().from('coach_athlete').insert({ coach_id: c.id, athlete_id: a.id, relationship, permission })
  if (error) throw error
}
const plansOf = async (id: string) =>
  (await admin().from('plans').select('id, goal_race, goal_date, goal_time, start_date').eq('athlete_id', id)).data!
const invite = async (c: Person) => {
  const { data, error } = await c.client.rpc('create_invite', {
    p_athlete_name: 'x', p_goal_race: 'Harbor City Half', p_goal_distance: '13.1 mi', p_goal_date: '2027-04-18' })
  if (error) throw error
  return data as string
}

beforeAll(resetRateLimits)

describe('ensure_plan', () => {
  it('two people adding a first plan at once get one plan', async () => {
    const [c, a] = await Promise.all([coach(), athlete()])
    await link(c, a, 'head', 'admin')
    const got = await Promise.all([a, c, a, c].map((p) => p.client.rpc('ensure_plan', { p_athlete_id: a.id })))
    expect(got.map((r) => r.error)).toEqual([null, null, null, null])
    expect(new Set(got.map((r) => r.data)).size).toBe(1)
    expect(await plansOf(a.id)).toHaveLength(1)
  })

  it("only the athlete or a coach who can edit creates it", async () => {
    const [reader, stranger, a] = await Promise.all([coach(), coach(), athlete()])
    await link(reader, a, 'assistant', 'read')
    expect((await stranger.client.rpc('ensure_plan', { p_athlete_id: a.id })).error).not.toBeNull()
    expect((await reader.client.rpc('ensure_plan', { p_athlete_id: a.id })).error).not.toBeNull()
    expect(await plansOf(a.id)).toHaveLength(0)
  })

  it("starting their own plan makes a coach an athlete too", async () => {
    const c = await coach()
    await admin().from('profiles').update({ is_athlete: false }).eq('id', c.id)
    expect((await c.client.rpc('ensure_plan', { p_athlete_id: c.id })).error).toBeNull()
    const { data } = await admin().from('profiles').select('is_athlete, is_coach').eq('id', c.id).single()
    expect(data).toEqual({ is_athlete: true, is_coach: true })
  })

  it('a second plan is refused', async () => {
    const a = await athlete()
    await admin().from('plans').insert({ athlete_id: a.id })
    expect((await admin().from('plans').insert({ athlete_id: a.id })).error?.code).toBe('23505')
  })
})

// A unique CONSTRAINT would make PostgREST return `plans` as one object, which
// breaks the released website's roster. The index must not change the shape.
it('the roster query still gets plans as a list', async () => {
  const a = await athlete()
  await a.client.rpc('ensure_plan', { p_athlete_id: a.id })
  const { data, error } = await a.client.from('profiles').select('*, plans(*)').eq('id', a.id).single()
  expect(error).toBeNull()
  expect(Array.isArray((data as any).plans)).toBe(true)
  expect((data as any).plans).toHaveLength(1)
})

describe('race details', () => {
  it('an invite fills a missing race', async () => {
    const [c, a] = await Promise.all([coach(), athlete()])
    await a.client.rpc('ensure_plan', { p_athlete_id: a.id })
    expect((await a.client.rpc('redeem_invite', { p_code: await invite(c) })).error).toBeNull()
    expect(await plansOf(a.id)).toMatchObject([{ goal_race: 'Harbor City Half', goal_date: '2027-04-18' }])
  })

  it("an invite never replaces the athlete's race", async () => {
    const [c, a] = await Promise.all([coach(), athlete()])
    const goal = await a.client.rpc('update_my_goal', {
      p_goal_race: 'My Own Marathon', p_goal_distance: '26.2 mi', p_goal_date: '2027-10-10', p_goal_time: '3:59:00' })
    expect(goal.error).toBeNull() // no plan yet: this creates it
    expect((await a.client.rpc('redeem_invite', { p_code: await invite(c) })).error).toBeNull()
    expect(await plansOf(a.id)).toMatchObject([{ goal_race: 'My Own Marathon', goal_date: '2027-10-10', goal_time: '3:59:00' }])
  })
})
