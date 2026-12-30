import 'dotenv/config'
import { describe, it, expect } from 'vitest'
import { randomUUID } from 'node:crypto'
import { admin, signIn } from './helpers'

// FUNCTIONS_URL points the tests at another local functions runtime.
const FN_URL = `${process.env.FUNCTIONS_URL ?? `${process.env.SUPABASE_URL}/functions/v1`}/coach-signup`

// Cloudflare's dummy token; the function's default test secret accepts it.
const CAPTCHA = 'XXXX.DUMMY.TOKEN.XXXX'

async function callSignup(body: Record<string, unknown>) {
  const res = await fetch(FN_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: process.env.SUPABASE_ANON_KEY! },
    body: JSON.stringify({ captchaToken: CAPTCHA, ...body }),
  })
  return { status: res.status, json: await res.json().catch(() => ({})) }
}

describe('coach-signup edge function', () => {
  it('creates a coach with the chosen title, who can sign in once their email is confirmed', async () => {
    const email = `coach-${randomUUID()}@test.recbuddy.app`
    const { status, json } = await callSignup({ name: 'Edge Coach', email, password: 'test-password-123', title: 'Head Coach' })
    expect(status).toBe(200)
    // Signup doesn't auto-confirm (stops account squatting); confirm as the email link would.
    await admin().auth.admin.updateUserById(json.id, { email_confirm: true })
    const client = await signIn(email, 'test-password-123')
    const { data } = await client.from('profiles').select('role,title').eq('email', email).single()
    expect(data!.role).toBe('coach')
    expect(data!.title).toBe('Head Coach')
  })

  it('takes specialties and the listing choice instead of a title', async () => {
    const email = `coach-${randomUUID()}@test.recbuddy.app`
    const { status, json } = await callSignup({ name: 'Tri Coach', email, password: 'test-password-123', specialties: ['running', 'swimming'], organization: '  Harbor Tri Club ', bio: 'Ironman coach', website: 'https://harbortri.com', listed: true })
    expect(status).toBe(200)
    const { data } = await admin().from('profiles').select('role,title,specialties,organization,bio,website,listed_to_athletes').eq('id', json.id).single()
    expect(data).toEqual({ role: 'coach', title: null, specialties: ['running', 'swimming'], organization: 'Harbor Tri Club', bio: 'Ironman coach', website: 'https://harbortri.com', listed_to_athletes: true })
    const bad = { name: 'X', password: 'test-password-123' }
    expect((await callSignup({ ...bad, email: `x-${randomUUID()}@test.recbuddy.app`, specialties: [] })).status).toBe(400)
    expect((await callSignup({ ...bad, email: `x-${randomUUID()}@test.recbuddy.app`, specialties: ['wizardry'] })).status).toBe(400)
    expect((await callSignup({ ...bad, email: `x-${randomUUID()}@test.recbuddy.app`, specialties: ['running'], website: 'javascript:alert(1)' })).status).toBe(400)
  })

  it('refuses signup without a passing captcha', async () => {
    const { status } = await callSignup({ name: 'Bot', email: `bot-${randomUUID()}@test.recbuddy.app`, password: 'test-password-123', title: 'Head Coach', captchaToken: '' })
    expect(status).toBe(400)
  })

  it('rejects a duplicate email', async () => {
    const email = `dupe-${randomUUID()}@test.recbuddy.app`
    await callSignup({ name: 'A', email, password: 'test-password-123', title: 'Head Coach' })
    const { status } = await callSignup({ name: 'B', email, password: 'test-password-123', title: 'Head Coach' })
    expect(status).toBeGreaterThanOrEqual(400)
  })
})

describe('coach-signup with Google or Apple (sso mode)', () => {
  async function callSso(accessToken: string | null, body: Record<string, unknown>) {
    const res = await fetch(FN_URL, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        apikey: process.env.SUPABASE_ANON_KEY!,
        ...(accessToken ? { Authorization: `Bearer ${accessToken}` } : {}),
      },
      body: JSON.stringify({ captchaToken: CAPTCHA, sso: true, ...body }),
    })
    return { status: res.status, json: await res.json().catch(() => ({})) }
  }

  async function newSession(meta: Record<string, unknown> = {}) {
    const email = `sso-${randomUUID()}@test.recbuddy.app`
    const { data } = await admin().auth.admin.createUser({ email, password: 'test-password-123', email_confirm: true, user_metadata: { full_name: 'Sso Coach', ...meta } })
    const client = await signIn(email, 'test-password-123')
    const { data: s } = await client.auth.getSession()
    return { id: data.user!.id, token: s.session!.access_token }
  }

  it('makes a brand-new account coach-only', async () => {
    const { id, token } = await newSession()
    const { status, json } = await callSso(token, { title: 'Strength Coach' })
    expect(status).toBe(200)
    expect(json.promoted).toBe(false)
    const { data } = await admin().from('profiles').select('role,title,is_coach,is_athlete,name').eq('id', id).single()
    expect(data).toMatchObject({ role: 'coach', title: 'Strength Coach', is_coach: true, is_athlete: false, name: 'Sso Coach' })
  })

  it('keeps the athlete role on an account with athlete activity', async () => {
    const { id, token } = await newSession({ experience_level: 'returning' })
    const { status, json } = await callSso(token, { title: 'Head Coach' })
    expect(status).toBe(200)
    expect(json.promoted).toBe(true)
    const { data } = await admin().from('profiles').select('is_coach,is_athlete').eq('id', id).single()
    expect(data).toMatchObject({ is_coach: true, is_athlete: true })
  })

  it('lets an athlete start coaching and keep training', async () => {
    const { id, token } = await newSession({ experience_level: 'returning' })
    expect((await callSso(token, { specialties: ['strength'], listed: false })).status).toBe(200)
    const { data } = await admin().from('profiles').select('role,is_coach,is_athlete,specialties,listed_to_athletes').eq('id', id).single()
    expect(data).toEqual({ role: 'athlete', is_coach: true, is_athlete: true, specialties: ['strength'], listed_to_athletes: false })
  })

  it('needs no captcha from a signed-in account, since its email is confirmed', async () => {
    const { id, token } = await newSession({ experience_level: 'returning' })
    expect((await callSso(token, { specialties: ['running'], captchaToken: undefined })).status).toBe(200)
    const { data } = await admin().from('profiles').select('is_coach').eq('id', id).single()
    expect(data!.is_coach).toBe(true)
  })

  it('requires a signed-in caller and a valid title', async () => {
    const { token } = await newSession()
    expect((await callSso(null, { title: 'Head Coach' })).status).toBe(401)
    expect((await callSso(token, { title: 'Wizard' })).status).toBe(400)
  })
})
