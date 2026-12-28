import { describe, it, expect, beforeAll, beforeEach } from 'vitest'
import type { SupabaseClient } from '@supabase/supabase-js'
import { admin, createAndSignIn } from './helpers'

// Who can change a workout. The athlete has master rights over their plan,
// except for workouts planned by a coach who is still on their team.

type Person = { id: string; email: string; client: SupabaseClient }
let dani: Person, marcus: Person, lena: Person, maya: Person, stranger: Person
let planId: string

const link = (coach: Person, relationship: string, permission: string) =>
  admin().from('coach_athlete').upsert(
    { coach_id: coach.id, athlete_id: maya.id, relationship, permission, can_edit_athlete_workouts: false })
const unlink = (coach: Person) =>
  admin().from('coach_athlete').delete().eq('coach_id', coach.id).eq('athlete_id', maya.id)
const letAthletesEdit = (coach: Person, on: boolean) =>
  admin().from('coach_settings').upsert({ coach_id: coach.id, athletes_can_edit: on })
const allowMine = (coach: Person, on: boolean) =>
  admin().from('coach_athlete').update({ can_edit_athlete_workouts: on }).eq('coach_id', coach.id).eq('athlete_id', maya.id)

const row = (over: object = {}) =>
  ({ plan_id: planId, athlete_id: maya.id, date: '2026-12-01', type: 'easy', title: 'Easy Run', ...over })
async function addAs(client: SupabaseClient, over: object = {}) {
  const { data, error } = await client.from('workouts').insert(row(over)).select().single()
  if (error) throw error
  return data as any
}
async function tryEdit(client: SupabaseClient, id: string, patch: object = { note: 'changed' }) {
  const { data, error } = await client.from('workouts').update(patch).eq('id', id).select('id')
  if (error) throw error
  return data!.length
}
async function tryDelete(client: SupabaseClient, id: string) {
  const { data, error } = await client.from('workouts').delete().eq('id', id).select('id')
  if (error) throw error
  return data!.length
}

beforeAll(async () => {
  const coach = (name: string) => createAndSignIn({ role: 'coach', name, title: 'Head Coach' })
  ;[dani, marcus, lena, maya, stranger] = await Promise.all([
    coach('Dani Brooks'), coach('Marcus Lee'), coach('Lena Ortiz'),
    createAndSignIn({ role: 'athlete', name: 'Maya Chen' }), createAndSignIn({ role: 'athlete', name: 'Stranger' }),
  ])
  const { data, error } = await admin().from('plans').insert({ athlete_id: maya.id }).select().single()
  if (error) throw error
  planId = data!.id
})

beforeEach(async () => {
  for (const r of await Promise.all([
    link(dani, 'head', 'admin'), link(marcus, 'assistant', 'edit'), link(lena, 'assistant', 'read'),
    letAthletesEdit(dani, false), letAthletesEdit(marcus, false),
  ])) if (r.error) throw r.error
})

describe('coaches', () => {
  it("a coach with edit changes another coach's workout", async () => {
    const w = await addAs(dani.client)
    expect(await tryEdit(marcus.client, w.id)).toBe(1)
  })

  it('a read coach changes nothing', async () => {
    const w = await addAs(dani.client)
    expect(await tryEdit(lena.client, w.id)).toBe(0)
    expect(await tryDelete(lena.client, w.id)).toBe(0)
    await expect(addAs(lena.client)).rejects.toBeTruthy()
  })

  it("a coach can't change an athlete's workout until allowed", async () => {
    const w = await addAs(maya.client)
    expect(await tryEdit(dani.client, w.id)).toBe(0)
    await allowMine(dani, true)
    expect(await tryEdit(dani.client, w.id)).toBe(1)
    expect(await tryEdit(marcus.client, w.id)).toBe(0)
    await allowMine(lena, true)
    expect(await tryEdit(lena.client, w.id)).toBe(0) // Read access still wins
  })
})

describe('the athlete', () => {
  it("an athlete can't change a coach's workout", async () => {
    const w = await addAs(dani.client)
    expect(await tryEdit(maya.client, w.id)).toBe(0)
    expect(await tryDelete(maya.client, w.id)).toBe(0)
  })

  it("the planning coach's switch lets the athlete in", async () => {
    const [d, m] = [await addAs(dani.client), await addAs(marcus.client)]
    await letAthletesEdit(dani, true)
    expect(await tryEdit(maya.client, d.id)).toBe(1)
    expect(await tryEdit(maya.client, m.id)).toBe(0)
  })

  it('older workouts follow the head coach', async () => {
    const w = await addAs(admin())
    expect([w.created_by, w.created_by_coach]).toEqual([null, null])
    expect(await tryEdit(maya.client, w.id)).toBe(0)
    await letAthletesEdit(dani, true)
    expect(await tryEdit(maya.client, w.id)).toBe(1)
    await letAthletesEdit(dani, false)
    await unlink(dani)
    expect(await tryEdit(maya.client, w.id)).toBe(1)
  })

  it("a departed coach's workout is the athlete's", async () => {
    const w = await addAs(marcus.client)
    expect(await tryEdit(maya.client, w.id)).toBe(0)
    await unlink(marcus)
    expect(await tryEdit(maya.client, w.id)).toBe(1)
  })

  it("a deleted coach's workout is the athlete's", async () => {
    const gone = await createAndSignIn({ role: 'coach', name: 'Gone Coach', title: 'Head Coach' })
    await link(gone, 'assistant', 'edit')
    const w = await addAs(gone.client)
    const del = await admin().auth.admin.deleteUser(gone.id)
    expect(del.error).toBeNull()
    const { data } = await admin().from('workouts').select('created_by, created_by_coach').eq('id', w.id).single()
    expect(data).toEqual({ created_by: null, created_by_coach: true })
    expect(await tryEdit(maya.client, w.id)).toBe(1)
  })

  it('a self-coached person edits everything of their own', async () => {
    const solo = await createAndSignIn({ role: 'coach', name: 'Solo', title: 'Head Coach' })
    await admin().from('coach_athlete').insert({ coach_id: solo.id, athlete_id: solo.id, relationship: 'head', permission: 'admin' })
    const plan = await admin().from('plans').insert({ athlete_id: solo.id }).select().single()
    const mine = { athlete_id: solo.id, plan_id: plan.data!.id }
    expect(await tryEdit(solo.client, (await addAs(solo.client, mine)).id)).toBe(1)
    expect(await tryEdit(solo.client, (await addAs(admin(), mine)).id)).toBe(1)
  })
})

describe('limits on everyone', () => {
  it('nobody changes a completed workout', async () => {
    const [coachs, own] = [await addAs(dani.client), await addAs(maya.client)]
    for (const id of [coachs.id, own.id]) {
      const done = await maya.client.rpc('mark_workout_status', { p_workout_id: id, p_status: 'done' })
      expect(done.error).toBeNull()
    }
    for (const [who, id] of [[dani, coachs.id], [maya, own.id]] as const) {
      expect(await tryEdit(who.client, id)).toBe(0)
      expect(await tryEdit(who.client, id, { date: '2026-12-02' })).toBe(0)
      expect(await tryDelete(who.client, id)).toBe(0)
    }
    await maya.client.rpc('mark_workout_status', { p_workout_id: coachs.id, p_status: 'planned' })
    expect(await tryEdit(dani.client, coachs.id)).toBe(1)
  })

  it('only the athlete completes a workout', async () => {
    const w = await addAs(dani.client)
    await expect(tryEdit(dani.client, w.id, { status: 'done' })).rejects.toBeTruthy()
    await expect(addAs(dani.client, { status: 'done' })).rejects.toBeTruthy()
  })

  it("creator fields can't be set or changed", async () => {
    const w = await addAs(maya.client, { created_by: dani.id, created_by_coach: true })
    expect([w.created_by, w.created_by_coach]).toEqual([maya.id, false])
    await expect(tryEdit(maya.client, w.id, { created_by: null })).rejects.toBeTruthy()
    await expect(tryEdit(maya.client, w.id, { created_by_coach: true })).rejects.toBeTruthy()
  })

  it("a workout can't move to another athlete", async () => {
    const w = await addAs(dani.client)
    await admin().from('coach_athlete').upsert({ coach_id: dani.id, athlete_id: stranger.id, relationship: 'head', permission: 'admin' })
    await expect(tryEdit(dani.client, w.id, { athlete_id: stranger.id })).rejects.toBeTruthy()
    await admin().from('coach_athlete').delete().eq('coach_id', dani.id).eq('athlete_id', stranger.id)
  })

  it('only the athlete writes logged runs', async () => {
    const w = await addAs(dani.client)
    const log = { workout_id: w.id, athlete_id: maya.id, dist: 4, time: '40:00', source: 'manual' }
    expect((await dani.client.from('workout_actuals').insert(log)).error).not.toBeNull()
    const mine = await maya.client.from('workout_actuals').insert(log).select().single()
    expect(mine.error).toBeNull()
    const edit = await dani.client.from('workout_actuals').update({ dist: 99 }).eq('id', mine.data!.id).select('id')
    expect(edit.data ?? []).toHaveLength(0)
  })
})

describe('what the apps read', () => {
  it('each workout says whether I can edit it and who planned it', async () => {
    const w = await addAs(dani.client)
    const read = async (p: Person) =>
      (await p.client.from('workouts').select('*, can_edit_workout, created_by_name').eq('id', w.id).single()).data as any
    expect(await read(maya)).toMatchObject({ can_edit_workout: false, created_by_name: 'Dani Brooks' })
    expect(await read(marcus)).toMatchObject({ can_edit_workout: true, created_by_name: 'Dani Brooks' })
    expect(await read(lena)).toMatchObject({ can_edit_workout: false })
  })

  it('creator names stay private', async () => {
    const w = await addAs(dani.client)
    const forged = await stranger.client.rpc('created_by_name', { w })
    expect(forged.data ?? null).toBeNull()
    const ownRow = { ...w, id: crypto.randomUUID(), athlete_id: stranger.id }
    expect((await stranger.client.rpc('created_by_name', { w: ownRow })).data ?? null).toBeNull()
  })
})
