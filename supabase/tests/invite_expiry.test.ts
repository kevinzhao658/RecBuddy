import 'dotenv/config'
import { describe, it, expect, beforeAll } from 'vitest'
import { admin, createAndSignIn, resetRateLimits } from './helpers'

const DAY = 86_400_000
const ago = (days: number) => new Date(Date.now() - days * DAY).toISOString()

async function coachWithCode() {
  const coach = await createAndSignIn({ role: 'coach', name: 'Code Coach', title: 'Head Coach' })
  const { data: code, error } = await coach.client.rpc('create_invite', { p_athlete_name: 'Bob' })
  expect(error).toBeNull()
  return { coach, code: code as string }
}

describe('invite codes expire', () => {
  beforeAll(resetRateLimits)
  it('a new code lasts 14 days', async () => {
    const { code } = await coachWithCode()
    const { data } = await admin().from('invites').select('expires_at').eq('code', code).single()
    const days = (Date.parse(data!.expires_at) - Date.now()) / DAY
    expect(days).toBeGreaterThan(13.9)
    expect(days).toBeLessThan(14.1)
  })

  it('an expired code no longer connects anyone, and says why', async () => {
    const { code } = await coachWithCode()
    await admin().from('invites').update({ expires_at: ago(1) }).eq('code', code)
    const athlete = await createAndSignIn({ role: 'athlete', name: 'Late Athlete' })
    const { data: preview } = await athlete.client.rpc('resolve_invite', { p_code: code })
    expect(preview).toEqual([])
    const { error } = await athlete.client.rpc('redeem_invite', { p_code: code })
    expect(error?.message).toContain('expired')
  })

  it("a new code clears only this coach's unused codes that expired over 30 days ago", async () => {
    const { coach } = await coachWithCode()
    const other = await createAndSignIn({ role: 'coach', name: 'Code Coach', title: 'Head Coach' })
    const row = (tag: string, coach_id: string, expires_at: string, consumed_at: string | null = null) =>
      ({ code: `${tag}-${coach.id}`, coach_id, expires_at, consumed_at })
    await admin().from('invites').insert([
      row('old', coach.id, ago(31)), row('recent', coach.id, ago(5)),
      row('used', coach.id, ago(31), ago(40)), row('theirs', other.id, ago(31)),
    ])
    await coach.client.rpc('create_invite', { p_athlete_name: 'Next' })
    const { data } = await admin().from('invites').select('code').like('code', `%-${coach.id}`)
    expect(data!.map((r) => r.code.split('-')[0]).sort()).toEqual(['recent', 'theirs', 'used'])
  })

  it('a code can never be saved without an expiry', async () => {
    const { code } = await coachWithCode()
    const { error } = await admin().from('invites').update({ expires_at: null }).eq('code', code)
    expect(error).not.toBeNull()
  })
})
