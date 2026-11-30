import { describe, it, expect } from 'vitest'
import { jwtPayload, signedInRecently, REAUTH_WINDOW_S } from '../functions/delete-account/reauth.ts'

function token(payload: unknown) {
  const b64 = (o: unknown) => Buffer.from(JSON.stringify(o)).toString('base64url')
  return `${b64({ alg: 'HS256' })}.${b64(payload)}.sig`
}

describe('delete-account re-verification', () => {
  const now = 1_800_000_000

  it('accepts a session that signed in within the window', () => {
    const p = jwtPayload(token({ amr: [{ method: 'oauth', timestamp: now - 60 }] }))
    expect(signedInRecently(p, now)).toBe(true)
  })

  it('rejects a session whose last sign-in is older than the window', () => {
    const p = jwtPayload(token({ amr: [{ method: 'password', timestamp: now - REAUTH_WINDOW_S - 1 }] }))
    expect(signedInRecently(p, now)).toBe(false)
  })

  it('uses the latest sign-in when a session has several', () => {
    const p = jwtPayload(token({ amr: [{ method: 'password', timestamp: now - 99999 }, { method: 'oauth', timestamp: now - 5 }] }))
    expect(signedInRecently(p, now)).toBe(true)
  })

  it('rejects tokens without sign-in times, future times, and garbage', () => {
    expect(signedInRecently(jwtPayload(token({})), now)).toBe(false)
    expect(signedInRecently(jwtPayload(token({ amr: [{ method: 'oauth' }] })), now)).toBe(false)
    expect(signedInRecently(jwtPayload(token({ amr: [{ timestamp: now + 3600 }] })), now)).toBe(false)
    expect(jwtPayload('not-a-jwt')).toBeNull()
    expect(signedInRecently(jwtPayload('a.!!!.c'), now)).toBe(false)
  })
})
