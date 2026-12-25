import { describe, it, expect, beforeAll, beforeEach } from 'vitest'
import type { SupabaseClient } from '@supabase/supabase-js'
import { admin, createAndSignIn } from './helpers'

// save_workout: one form, any number of days, all or nothing.

type Person = { id: string; client: SupabaseClient }
let dani: Person, marcus: Person, maya: Person

const fields = (over: object = {}) => ({
  type: 'tempo', title: 'Tempo Run', dist: 6.5, pace: '8:10/mi', est_minutes: 53, dur: null,
  note: 'Steady', sets: [['Warm up', '1 mi easy']], ...over })
const save = async (p: Person, days: string[], over: object = {}, id: string | null = null) => {
  const { data, error } = await p.client.rpc('save_workout', {
    p_athlete_id: maya.id, p_days: days, p_fields: fields(over), p_workout_id: id })
  return { rows: (data ?? []) as any[], error }
}
const all = async () =>
  (await admin().from('workouts').select('*').eq('athlete_id', maya.id).order('date')).data as any[]

beforeAll(async () => {
  ;[dani, marcus] = await Promise.all(['Dani', 'Marcus'].map((name) => createAndSignIn({ role: 'coach', name, title: 'Head Coach' })))
})
beforeEach(async () => {
  maya = await createAndSignIn({ role: 'athlete', name: 'Maya' })
  const { error } = await admin().from('coach_athlete').insert([
    { coach_id: dani.id, athlete_id: maya.id, relationship: 'head', permission: 'admin' },
    { coach_id: marcus.id, athlete_id: maya.id, relationship: 'assistant', permission: 'edit' }])
  if (error) throw error
})

describe('adding', () => {
  it('adds an independent copy on each day', async () => {
    const { rows, error } = await save(dani, ['2026-12-31', '2026-12-29', '2027-01-02', '2026-12-29'])
    expect(error).toBeNull()
    expect(rows.map((r) => r.date).sort()).toEqual(['2026-12-29', '2026-12-31', '2027-01-02'])
    expect(rows[0]).toMatchObject({ type: 'tempo', title: 'Tempo Run', dist: 6.5, pace: '8:10/mi', est_minutes: 53,
      note: 'Steady', sets: [['Warm up', '1 mi easy']], status: 'planned', created_by: dani.id })
    expect(new Set(rows.map((r) => r.id)).size).toBe(3)
  })

  it("an athlete's first workout creates their plan", async () => {
    const { rows, error } = await save(maya, ['2026-12-29'])
    expect(error).toBeNull()
    expect(rows[0]).toMatchObject({ created_by: maya.id, created_by_coach: false })
    expect((await admin().from('plans').select('id').eq('athlete_id', maya.id)).data).toHaveLength(1)
  })

  it('a rest day is saved with status rest', async () => {
    const { rows } = await save(dani, ['2026-12-29'], { type: 'rest', title: 'Rest Day', dist: null, pace: null, est_minutes: null })
    expect(rows[0].status).toBe('rest')
  })

  it('a stranger adds nothing', async () => {
    const s = await createAndSignIn({ role: 'coach', name: 'S', title: 'Head Coach' })
    expect((await save(s, ['2026-12-29'])).error).not.toBeNull()
    expect(await all()).toHaveLength(0)
  })
})

describe('editing', () => {
  it('keeps the original when its day is still selected', async () => {
    const id = (await save(dani, ['2026-12-29'])).rows[0].id
    const { rows } = await save(marcus, ['2026-12-28', '2026-12-29'], { title: 'Hills' }, id)
    expect(rows).toHaveLength(2)
    const now = await all()
    expect(now.map((w) => [w.date, w.title])).toEqual([['2026-12-28', 'Hills'], ['2026-12-29', 'Hills']])
    expect(now[1]).toMatchObject({ id, created_by: dani.id })   // still Dani's
    expect(now[0].created_by).toBe(marcus.id)                   // the copy is Marcus's
  })

  it('moves the original to the earliest selected day', async () => {
    const id = (await save(dani, ['2026-12-29'])).rows[0].id
    await save(dani, ['2027-01-05', '2027-01-01'], {}, id)
    const now = await all()
    expect(now.map((w) => w.date)).toEqual(['2027-01-01', '2027-01-05'])
    expect(now[0].id).toBe(id)
  })

  it('a refused edit raises and saves nothing', async () => {
    const id = (await save(dani, ['2026-12-29'])).rows[0].id
    const { error } = await save(maya, ['2026-12-29', '2026-12-30'], { title: 'Mine now' }, id)
    expect(error?.message).toBe("you can't change this workout")
    expect((await all()).map((w) => w.title)).toEqual(['Tempo Run'])
  })

  it('a completed workout is refused', async () => {
    const id = (await save(maya, ['2026-12-29'])).rows[0].id
    await maya.client.rpc('mark_workout_status', { p_workout_id: id, p_status: 'done' })
    expect((await save(maya, ['2026-12-30'], {}, id)).error?.message).toBe("you can't change this workout")
  })

  it("can't edit one athlete's workout as another athlete's", async () => {
    const id = (await save(dani, ['2026-12-29'])).rows[0].id
    const { error } = await dani.client.rpc('save_workout', {
      p_athlete_id: dani.id, p_days: ['2026-12-29'], p_fields: fields(), p_workout_id: id })
    expect(error).not.toBeNull()
    expect((await admin().from('workouts').select('id').eq('athlete_id', dani.id)).data).toHaveLength(0)
  })
})

describe('bad input saves nothing', () => {
  const many = Array.from({ length: 63 }, (_, i) => new Date(Date.UTC(2027, 0, 1 + i)).toISOString().slice(0, 10))
  it.each([
    ['no days', [], {}], ['63 days', many, {}], ['an empty title', ['2026-12-29'], { title: '  ' }],
    ['a day that does not exist', ['2026-12-29', '2027-02-30'], {}], ['an unknown type', ['2026-12-29'], { type: 'swim' }],
  ])('%s', async (_n, days, over) => {
    expect((await save(dani, days as string[], over)).error).not.toBeNull()
    expect(await all()).toHaveLength(0)
  })
})
