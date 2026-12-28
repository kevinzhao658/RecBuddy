import { describe, it, expect, beforeAll, beforeEach } from 'vitest'
import type { SupabaseClient } from '@supabase/supabase-js'
import { admin, addCoCoach, createAndSignIn } from './helpers'

// Roles belong to the head coach. Access belongs to the head coach and the
// athlete. The athlete can always remove anyone.

type Person = { id: string; client: SupabaseClient }
let dani: Person, marcus: Person, lena: Person, maya: Person

const team = async () => {
  const { data } = await admin().from('coach_athlete')
    .select('coach_id, relationship, permission, can_edit_athlete_workouts').eq('athlete_id', maya.id)
  return Object.fromEntries(data!.map((r) => [r.coach_id, r]))
}
const setRole = (p: Person, coach: Person, role: string) =>
  p.client.rpc('set_coach_role', { p_coach_id: coach.id, p_athlete_id: maya.id, p_role: role })
const setAccess = (p: Person, coach: Person, permission: string) =>
  p.client.rpc('set_coach_permission', { p_coach_id: coach.id, p_athlete_id: maya.id, p_permission: permission })
const remove = async (p: Person, coach: Person) =>
  ((await p.client.from('coach_athlete').delete().eq('coach_id', coach.id).eq('athlete_id', maya.id).select()).data ?? []).length

beforeAll(async () => {
  ;[dani, marcus, lena] = await Promise.all(['Dani', 'Marcus', 'Lena'].map((name) => createAndSignIn({ role: 'coach', name, title: 'Head Coach' })))
})
// Dani is head. Marcus is an assistant with Admin access. Lena can only read.
beforeEach(async () => {
  maya = await createAndSignIn({ role: 'athlete', name: 'Maya' })
  const { error } = await admin().from('coach_athlete').insert([
    { coach_id: dani.id, athlete_id: maya.id, relationship: 'head', permission: 'admin' },
    { coach_id: marcus.id, athlete_id: maya.id, relationship: 'assistant', permission: 'admin' },
    { coach_id: lena.id, athlete_id: maya.id, relationship: 'assistant', permission: 'read' }])
  if (error) throw error
})

describe('access', () => {
  it('the head coach and the athlete can set it', async () => {
    expect((await setAccess(dani, lena, 'edit')).error).toBeNull()
    expect((await team())[lena.id].permission).toBe('edit')
    expect((await setAccess(maya, lena, 'read')).error).toBeNull()
    expect((await team())[lena.id].permission).toBe('read')
  })
  it("another admin coach can't, for others or themselves", async () => {
    expect((await setAccess(marcus, lena, 'edit')).error).not.toBeNull()
    expect((await setAccess(marcus, marcus, 'read')).error).not.toBeNull()
  })
})

describe('roles', () => {
  it('a new head coach gets admin, and the old one stays as an admin assistant', async () => {
    expect((await setRole(dani, lena, 'head')).error).toBeNull()
    expect(await team()).toMatchObject({
      [lena.id]: { relationship: 'head', permission: 'admin' },
      [dani.id]: { relationship: 'assistant', permission: 'admin' } })
  })
  it('only the head coach changes them', async () => {
    for (const p of [marcus, lena, maya]) expect((await setRole(p, marcus, 'head')).error).not.toBeNull()
    expect((await team())[dani.id].relationship).toBe('head')
  })
  it('the athlete can name a head coach when there is none', async () => {
    await remove(maya, dani)
    expect((await setRole(marcus, marcus, 'head')).error).not.toBeNull()
    expect((await setRole(maya, marcus, 'head')).error).toBeNull()
    expect((await team())[marcus.id]).toMatchObject({ relationship: 'head', permission: 'admin' })
  })
  it("a head coach can't step down without naming someone", async () => {
    expect((await setRole(dani, dani, 'assistant')).error).not.toBeNull()
  })
  it('there is never a second head coach', async () => {
    const { error } = await admin().from('coach_athlete').update({ relationship: 'head' }).eq('coach_id', marcus.id).eq('athlete_id', maya.id)
    expect(error?.code).toBe('23505')
    await Promise.all([setRole(dani, marcus, 'head'), setRole(dani, lena, 'head')])
    expect(Object.values(await team()).filter((r: any) => r.relationship === 'head')).toHaveLength(1)
  })
  it('naming someone who is not on the team fails and changes nothing', async () => {
    const x = await createAndSignIn({ role: 'coach', name: 'X', title: 'Head Coach' })
    expect((await setRole(dani, x, 'head')).error).not.toBeNull()
    expect((await team())[dani.id].relationship).toBe('head')
  })
})

describe('removing a coach', () => {
  it('the head coach, the athlete, and the coach on the link can', async () => {
    expect(await remove(dani, marcus)).toBe(1)
    expect(await remove(lena, lena)).toBe(1)
    expect(await remove(maya, dani)).toBe(1)
  })
  it("another admin can't", async () => {
    expect(await remove(marcus, lena)).toBe(0)
    expect(await remove(marcus, dani)).toBe(0)
  })
})

describe('the athlete’s own workouts', () => {
  const allow = (p: Person, coach: Person, on: boolean) =>
    p.client.rpc('set_coach_can_edit_mine', { p_coach_id: coach.id, p_allowed: on })
  it('only the athlete lets a coach change them', async () => {
    expect((await allow(maya, marcus, true)).error).toBeNull()
    expect((await team())[marcus.id].can_edit_athlete_workouts).toBe(true)
    expect((await allow(dani, lena, true)).error).not.toBeNull()
    const { data } = await marcus.client.rpc('get_team', { p_athlete_id: maya.id })
    expect((data as any[]).find((r) => r.coach_id === marcus.id).can_edit_athlete_workouts).toBe(true)
  })
})

it('nobody adds or changes a link directly', async () => {
  const x = await createAndSignIn({ role: 'coach', name: 'X', title: 'Head Coach' })
  for (const p of [dani, marcus, maya]) {
    expect((await p.client.from('coach_athlete').insert({ coach_id: x.id, athlete_id: maya.id, relationship: 'assistant' })).error).not.toBeNull()
    const upd = await p.client.from('coach_athlete').update({ permission: 'admin', can_edit_athlete_workouts: true })
      .eq('coach_id', lena.id).eq('athlete_id', maya.id).select()
    expect(upd.data ?? []).toHaveLength(0)
  }
  expect((await team())[lena.id]).toMatchObject({ permission: 'read', can_edit_athlete_workouts: false })
})

it('an admin coach can still invite another coach', async () => {
  const x = await createAndSignIn({ role: 'coach', name: 'X', title: 'Head Coach' })
  await addCoCoach(marcus.client, maya.id, x)
  expect((await team())[x.id]).toMatchObject({ relationship: 'assistant', permission: 'edit' })
})
