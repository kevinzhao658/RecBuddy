import 'dotenv/config'
import { describe, it, expect } from 'vitest'
import { admin, createAndSignIn } from './helpers'

// FUNCTIONS_URL points the tests at another local functions runtime.
const FN_URL = `${process.env.FUNCTIONS_URL ?? `${process.env.SUPABASE_URL}/functions/v1`}/delete-account`

async function callDelete(accessToken: string, body: Record<string, unknown>) {
  const res = await fetch(FN_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: process.env.SUPABASE_ANON_KEY!, Authorization: `Bearer ${accessToken}` },
    body: JSON.stringify(body),
  })
  return { status: res.status, json: await res.json().catch(() => ({})) }
}

async function exists(id: string) {
  const { data } = await admin().auth.admin.getUserById(id)
  return !!data.user
}

describe('delete-account edge function', () => {
  it('refuses a wrong password and keeps the account', async () => {
    const { id, client } = await createAndSignIn({ role: 'athlete', name: 'Wrong Pw' })
    const { data } = await client.auth.getSession()
    const { status } = await callDelete(data.session!.access_token, { password: 'nope-nope-nope' })
    expect(status).toBe(403)
    expect(await exists(id)).toBe(true)
  })

  it('deletes with the right password', async () => {
    const { id, client } = await createAndSignIn({ role: 'athlete', name: 'Right Pw' })
    const { data } = await client.auth.getSession()
    const { status } = await callDelete(data.session!.access_token, { password: 'test-password-123' })
    expect(status).toBe(200)
    expect(await exists(id)).toBe(false)
  })

  it('deletes without a password when the session just signed in (Google or Apple accounts)', async () => {
    const { id, client } = await createAndSignIn({ role: 'athlete', name: 'Fresh Sso' })
    const { data } = await client.auth.getSession()
    const { status } = await callDelete(data.session!.access_token, {})
    expect(status).toBe(200)
    expect(await exists(id)).toBe(false)
  })

  it('still deletes when an Apple code comes in but revocation can’t run (no Apple key set locally)', async () => {
    const { id, client } = await createAndSignIn({ role: 'athlete', name: 'Apple Code' })
    const { data } = await client.auth.getSession()
    const { status } = await callDelete(data.session!.access_token, { apple_authorization_code: 'not-a-real-code' })
    expect(status).toBe(200)
    expect(await exists(id)).toBe(false)
  })
})
