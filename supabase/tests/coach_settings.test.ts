import { describe, it, expect } from 'vitest'
import { createAndSignIn } from './helpers'

const coach = () => createAndSignIn({ role: 'coach', name: 'Coach', title: 'Head Coach' })

describe('what counts as one emoji', () => {
  it('accepts single emojis of every kind, and nothing else', async () => {
    const c = await coach()
    const check = async (p: string) => (await c.client.rpc('is_celebration_emoji', { p })).data
    const yes = ['🎉', '❤️', '👍🏽', '👨‍👩‍👧', '👩🏽‍❤️‍💋‍👨🏽', '🇺🇸', '🏴󠁧󠁢󠁥󠁮󠁧󠁿', '1️⃣', '⭐', '✌🏿', '🫡', '☀️', '©️']
    const no = ['', 'a', '7', '#', '🎉🎉', '🎉 ', ' 🎉', 'hi🎉', '🎉hi', '<b>', 'こ', 'Ⓐ', '🇺', '👨‍', '\u200d', '\ufe0f',
      Array(8).fill('🔥').join('\u200d')]
    for (const e of yes) expect([e, await check(e)]).toEqual([e, true])
    for (const e of no) expect([e, await check(e)]).toEqual([e, false])
  })
})

describe('coach_settings', () => {
  it('starts with the defaults, and a coach changes only their own', async () => {
    const [a, b] = await Promise.all([coach(), coach()])
    const made = await a.client.from('coach_settings').upsert({ coach_id: a.id }).select().single()
    expect(made.data).toEqual({ coach_id: a.id, athletes_can_edit: false, celebration_emojis: ['🎉'], race_window_weeks: 2 })
    expect((await b.client.from('coach_settings').select().eq('coach_id', a.id)).data).toEqual([])
    expect((await b.client.from('coach_settings').update({ athletes_can_edit: true }).eq('coach_id', a.id).select()).data).toEqual([])
    expect((await b.client.from('coach_settings').insert({ coach_id: a.id })).error).not.toBeNull()
  })

  it("someone who isn't a coach can't have them", async () => {
    const m = await createAndSignIn({ role: 'athlete', name: 'Maya' })
    expect((await m.client.from('coach_settings').insert({ coach_id: m.id })).error).not.toBeNull()
  })

  it('holds one to four different emojis, and a window of 1 to 4 weeks or never', async () => {
    const c = await coach()
    const set = async (over: object) => (await c.client.from('coach_settings').upsert({ coach_id: c.id, ...over })).error
    for (const ok of [{ celebration_emojis: ['🔥', '🎉', '👏', '💪'] }, { race_window_weeks: null }, { race_window_weeks: 4 }]) expect(await set(ok)).toBeNull()
    for (const bad of [{ celebration_emojis: [] }, { celebration_emojis: ['🔥', '🎉', '👏', '💪', '⭐'] }, { celebration_emojis: ['🔥', '🔥'] },
      { celebration_emojis: ['great job'] }, { celebration_emojis: ['🔥', null] }, { race_window_weeks: 0 }, { race_window_weeks: 5 }]) {
      expect([bad, await set(bad)]).not.toEqual([bad, null])
    }
  })
})
