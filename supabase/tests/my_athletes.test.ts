import { describe, it, expect, beforeAll } from 'vitest'
import type { SupabaseClient } from '@supabase/supabase-js'
import { admin, createAndSignIn } from './helpers'

type Person = { id: string; client: SupabaseClient }
let dani: Person, marcus: Person, maya: Person, jonah: Person
const list = async (p: Person) => {
  const { data, error } = await p.client.rpc('my_athletes')
  if (error) throw error
  return data as any[]
}
const unread = async (p: Person, who: Person) => (await list(p)).find((r) => r.athlete_id === who.id).unread
const say = async (p: Person, thread: string) => {
  const { error } = await p.client.from('messages').insert({ thread_id: thread, from_user_id: p.id, kind: 'text', body: 'hi' })
  if (error) throw error
}

beforeAll(async () => {
  ;[dani, marcus, maya, jonah] = await Promise.all([
    ...['Dani', 'Marcus'].map((name) => createAndSignIn({ role: 'coach', name, title: 'Head Coach' })),
    ...['Maya', 'Jonah'].map((name) => createAndSignIn({ role: 'athlete', name }))])
  const { error } = await admin().from('coach_athlete').insert([
    { coach_id: dani.id, athlete_id: maya.id, relationship: 'head', permission: 'admin' },
    { coach_id: marcus.id, athlete_id: maya.id, relationship: 'assistant', permission: 'edit' },
    { coach_id: dani.id, athlete_id: jonah.id, relationship: 'assistant', permission: 'read' },
    { coach_id: dani.id, athlete_id: dani.id, relationship: 'head', permission: 'admin' }])
  if (error) throw error
  await maya.client.rpc('update_my_goal', { p_goal_race: 'Harbor City Half', p_goal_distance: '13.1 mi',
    p_goal_date: '2027-04-18', p_goal_time: null, p_start_date: '2026-11-30' })
})

it('lists each linked athlete once with their race, and never me', async () => {
  const rows = await list(dani)
  expect(rows.map((r) => r.name).sort()).toEqual(['Jonah', 'Maya'])
  expect(rows.find((r) => r.name === 'Maya')).toMatchObject({ athlete_id: maya.id, relationship: 'head', permission: 'admin',
    goal_race: 'Harbor City Half', goal_date: '2027-04-18', start_date: '2026-11-30', plan_week: 1, plan_weeks: 12, unread: false })
  expect(rows.find((r) => r.name === 'Jonah')).toMatchObject({ permission: 'read', goal_race: null, goal_date: null })
})

it('an athlete who coaches nobody gets nothing', async () => {
  expect(await list(maya)).toEqual([])
})

describe('unread', () => {
  it("counts the athlete's team message, not another coach's, until it's read", async () => {
    const { data: t } = await maya.client.rpc('team_thread_id', { p_athlete: maya.id })
    await say(marcus, t as string)
    expect(await unread(dani, maya)).toBe(false)
    await say(maya, t as string)
    expect(await unread(dani, maya)).toBe(true)
    expect(await unread(dani, jonah)).toBe(false)
    await dani.client.from('messages').update({ read: true }).eq('thread_id', t).neq('from_user_id', dani.id)
    expect(await unread(dani, maya)).toBe(false)
  })

  it('counts a one-to-one message until the chat is opened, but not a group', async () => {
    const one = (await dani.client.rpc('start_conversation', { p_user_ids: [maya.id] })).data as string
    await say(maya, one)
    expect(await unread(dani, maya)).toBe(true)
    await admin().from('thread_members').update({ last_read_at: new Date(Date.now() + 5000).toISOString() }).eq('thread_id', one).eq('user_id', dani.id)
    expect(await unread(dani, maya)).toBe(false)
    const group = (await dani.client.rpc('start_conversation', { p_user_ids: [maya.id, marcus.id], p_title: 'Trio' })).data as string
    await say(maya, group)
    expect(await unread(dani, maya)).toBe(false)
  })
})
