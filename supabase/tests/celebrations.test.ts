import { describe, it, expect, beforeAll, beforeEach } from 'vitest'
import type { SupabaseClient } from '@supabase/supabase-js'
import { admin, createAndSignIn, createUser } from './helpers'

// Coaches celebrate completed workouts with emojis. Only the athlete marks them seen.

type Person = { id: string; email: string; client: SupabaseClient }
let dani: Person, lena: Person, maya: Person, stranger: Person
let planId: string, workout: string

const link = (coach: { id: string }, relationship = 'assistant', permission = 'read') =>
  admin().from('coach_athlete').upsert({ coach_id: coach.id, athlete_id: maya.id, relationship, permission })
const celebrate = async (who: Person, emoji = '🎉', id = workout) =>
  (await who.client.rpc('celebrate_workout', { p_workout_id: id, p_emoji: emoji })).error?.message ?? null
const shown = async (who: Person) => {
  const { data, error } = await who.client.rpc('workout_celebrations_for', { p_workout_id: workout })
  if (error) throw error
  return (data as any[]).map((r) => `${r.coach_name} ${r.emoji}`)
}
const unseen = async (who: Person) => {
  const { data, error } = await who.client.rpc('my_unseen_celebrations')
  if (error) throw error
  return data as { id: string; workout_id: string; emoji: string }[]
}
const stored = async () => (await admin().from('workout_celebrations').select('*').eq('workout_id', workout)).data as any[]

beforeAll(async () => {
  const coach = (name: string) => createAndSignIn({ role: 'coach', name, title: 'Head Coach' })
  ;[dani, lena, stranger, maya] = await Promise.all([
    coach('Dani Brooks'), coach('Lena Ortiz'), coach('Stranger'), createAndSignIn({ role: 'athlete', name: 'Maya Chen' }),
  ])
  const { data, error } = await admin().from('plans').insert({ athlete_id: maya.id }).select().single()
  if (error) throw error
  planId = data!.id
})

beforeEach(async () => {
  await admin().from('user_blocks').delete().eq('blocker_id', maya.id)
  await admin().from('workouts').delete().eq('athlete_id', maya.id)
  for (const r of [await link(dani, 'head', 'admin'), await link(lena)]) if (r.error) throw r.error
  const { data, error } = await admin().from('workouts').insert(
    { plan_id: planId, athlete_id: maya.id, date: '2026-12-01', type: 'tempo', title: 'Tempo Run', status: 'done' }).select().single()
  if (error) throw error
  workout = data!.id
})

describe('celebrate_workout', () => {
  it('a read coach can celebrate', async () => {
    expect(await celebrate(lena)).toBeNull()
    expect(await shown(maya)).toEqual(['Lena Ortiz 🎉'])
    expect(await shown(dani)).toEqual(['Lena Ortiz 🎉'])
  })

  it('refuses a stranger and the athlete themselves', async () => {
    expect(await celebrate(stranger)).toBeTruthy()
    expect(await celebrate(maya)).toBeTruthy()
    await admin().from('profiles').update({ is_coach: true }).eq('id', maya.id)
    expect((await link(maya)).error).toBeNull()
    expect(await celebrate(maya)).toBeTruthy()
    await admin().from('coach_athlete').delete().eq('coach_id', maya.id)
    await admin().from('profiles').update({ is_coach: false }).eq('id', maya.id)
    expect(await stored()).toHaveLength(0)
  })

  it('refuses an unfinished workout, and text', async () => {
    for (const bad of ['hi', '1', '🎉🎉', '', ' 🎉']) expect(await celebrate(dani, bad), bad).toBeTruthy()
    await admin().from('workouts').update({ status: 'planned' }).eq('id', workout)
    expect(await celebrate(dani)).toBeTruthy()
    expect(await stored()).toHaveLength(0)
  })

  it('the same emoji twice counts once', async () => {
    expect(await celebrate(dani)).toBeNull()
    expect(await celebrate(dani)).toBeNull()
    expect(await stored()).toHaveLength(1)
  })

  it('refuses a sixth emoji, but repeating one of the five is fine', async () => {
    for (const e of ['🎉', '🔥', '👏', '💪', '🚀']) expect(await celebrate(dani, e)).toBeNull()
    expect(await celebrate(dani, '❤️')).toBeTruthy()
    expect(await celebrate(dani, '🔥')).toBeNull()
    expect(await celebrate(lena, '❤️')).toBeNull() // the limit is per coach
  })

  it('six sent at once store five', async () => {
    await Promise.all(['🎉', '🔥', '👏', '💪', '🚀', '❤️'].map((e) => celebrate(dani, e)))
    expect(await stored()).toHaveLength(5)
  })

  it("a suspended coach can't celebrate", async () => {
    await admin().from('profiles').update({ suspended_at: new Date().toISOString() }).eq('id', lena.id)
    const refused = await celebrate(lena)
    await admin().from('profiles').update({ suspended_at: null }).eq('id', lena.id)
    expect(refused).toBeTruthy()
    expect(await stored()).toHaveLength(0)
  })
})

describe('who sees them', () => {
  it("a blocked coach's celebrations disappear for everyone", async () => {
    await celebrate(dani); await celebrate(lena, '🔥')
    expect((await maya.client.rpc('block_user', { p_user_id: lena.id })).error).toBeNull()
    expect(await shown(maya)).toEqual(['Dani Brooks 🎉'])
    expect(await shown(dani)).toEqual(['Dani Brooks 🎉'])
    expect((await unseen(maya)).map((c) => c.emoji)).toEqual(['🎉'])
    const { data } = await maya.client.from('workout_celebrations').select('emoji')
    expect(data).toEqual([{ emoji: '🎉' }])
  })

  it('marking not done hides them and done brings them back', async () => {
    await celebrate(dani)
    await admin().from('workouts').update({ status: 'planned' }).eq('id', workout)
    expect(await shown(maya)).toEqual([])
    expect(await unseen(maya)).toEqual([])
    await admin().from('workouts').update({ status: 'done' }).eq('id', workout)
    expect(await shown(maya)).toEqual(['Dani Brooks 🎉'])
  })

  it('shows nothing to strangers or coaches who left', async () => {
    await celebrate(dani); await celebrate(lena)
    expect(await shown(stranger)).toEqual([])
    await admin().from('coach_athlete').delete().eq('coach_id', lena.id).eq('athlete_id', maya.id)
    expect(await shown(lena)).toEqual([])
    expect(await shown(maya)).toHaveLength(2)
  })
})

describe('seen', () => {
  it('only the athlete marks them seen', async () => {
    await celebrate(dani)
    const [c] = await unseen(maya)
    expect(c.workout_id).toBe(workout)
    expect(await unseen(dani)).toEqual([])
    await dani.client.rpc('mark_celebrations_seen', { p_ids: [c.id] })
    expect(await unseen(maya)).toHaveLength(1)
    expect((await maya.client.rpc('mark_celebrations_seen', { p_ids: [c.id] })).error).toBeNull()
    expect(await unseen(maya)).toEqual([])
    expect(await shown(maya)).toHaveLength(1)
  })
})

describe('the table', () => {
  it('nobody writes the table directly', async () => {
    await celebrate(dani)
    const row = { workout_id: workout, athlete_id: maya.id, coach_id: dani.id, emoji: '🔥' }
    for (const who of [dani, maya]) {
      expect((await who.client.from('workout_celebrations').insert({ ...row, coach_id: who.id })).error).toBeTruthy()
      await who.client.from('workout_celebrations').update({ emoji: '💩' }).eq('workout_id', workout)
      await who.client.from('workout_celebrations').delete().eq('workout_id', workout)
    }
    expect((await stored()).map((r) => r.emoji)).toEqual(['🎉'])
  })

  it('rows go when the workout or coach is deleted', async () => {
    const temp = await createUser({ role: 'coach', name: 'Temp Coach' })
    await admin().from('workout_celebrations').insert({ workout_id: workout, athlete_id: maya.id, coach_id: temp.id, emoji: '🎉' })
    expect(await stored()).toHaveLength(1)
    expect((await admin().auth.admin.deleteUser(temp.id)).error).toBeNull()
    expect(await stored()).toHaveLength(0)
    await celebrate(dani)
    expect((await admin().from('workouts').delete().eq('id', workout)).error).toBeNull()
    expect(await stored()).toHaveLength(0)
  })
})
