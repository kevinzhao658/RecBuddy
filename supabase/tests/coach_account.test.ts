import { describe, it, expect } from 'vitest'
import { isConfirmed, isNewCoach } from '../functions/coach-signup/account'

const HOUR = 60 * 60 * 1000
const now = Date.parse('2026-12-29T12:00:00Z')
const account = (hoursOld: number, meta: Record<string, unknown> = {}) => ({
  created_at: new Date(now - hoursOld * HOUR).toISOString(), user_metadata: meta,
})

describe('who coach-signup accepts without a human check', () => {
  it('needs a confirmed email', () => {
    expect(isConfirmed({ email_confirmed_at: '2026-12-29T11:00:00Z' })).toBe(true)
    expect(isConfirmed({})).toBe(false)
  })

  it('treats a brand-new account with no training as coach-only', () => {
    expect(isNewCoach(account(0.1), false, now)).toBe(true)
    expect(isNewCoach(account(0.1), true, now)).toBe(false)
    expect(isNewCoach(account(5), false, now)).toBe(false)
  })

  it('does the same for an iPhone coach sign-up, however late the email is confirmed', () => {
    const signedUpToCoach = { coaching: { specialties: ['running'] } }
    expect(isNewCoach(account(72, signedUpToCoach), false, now)).toBe(true)
    expect(isNewCoach(account(72, signedUpToCoach), true, now)).toBe(false)
  })

  it('and for someone who finishes registering long after an Apple or Google sign-in', () => {
    expect(isNewCoach(account(72, { registering: true }), false, now)).toBe(true)
  })
})
