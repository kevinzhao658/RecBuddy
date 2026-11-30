import { createClient } from 'jsr:@supabase/supabase-js@2'
import { jwtPayload, signedInRecently } from './reauth.ts'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

// Permanently delete the CALLER's own account. Authenticated (verify_jwt is on):
// the platform checks the JWT before we run. We then re-verify the person so a
// hijacked session alone can't destroy an account, in one of two ways:
//   - { password }: the account's password, checked with a fresh sign-in.
//   - no password: the session must have signed in within the last 10 minutes
//     (Google or Apple accounts have no password; the app re-runs that sign-in).
// With { apple_authorization_code } we also revoke the person's Sign in with
// Apple tokens (App Store 5.1.1(v)). Deleting the auth user cascades through
// profiles to all owned rows.
const GENERIC = 'Could not delete the account. Please try again.'
const REAUTH = 'Please sign in again to confirm it’s you, then delete your account.'

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  try {
    const body = await req.json().catch(() => ({}))
    const password: string | undefined = body.password || undefined
    const appleCode: string | undefined = body.apple_authorization_code || undefined

    // Resolve the caller from their JWT.
    const authHeader = req.headers.get('Authorization') ?? ''
    const caller = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_ANON_KEY')!,
      { global: { headers: { Authorization: authHeader } }, auth: { autoRefreshToken: false, persistSession: false } },
    )
    const { data: u, error: uErr } = await caller.auth.getUser()
    if (uErr || !u.user) return json({ error: 'Not signed in.' }, 401)

    if (password) {
      if (!u.user.email) return json({ error: 'Password is incorrect.' }, 403)
      // Re-verify the password (fresh sign-in on a throwaway client).
      const check = createClient(
        Deno.env.get('SUPABASE_URL')!,
        Deno.env.get('SUPABASE_ANON_KEY')!,
        { auth: { autoRefreshToken: false, persistSession: false } },
      )
      const { error: pwErr } = await check.auth.signInWithPassword({ email: u.user.email, password })
      if (pwErr) return json({ error: 'Password is incorrect.' }, 403)
    } else {
      const token = authHeader.replace(/^Bearer\s+/i, '')
      if (!signedInRecently(jwtPayload(token), Math.floor(Date.now() / 1000))) {
        return json({ error: REAUTH, reauth: true }, 403)
      }
    }

    if (appleCode) {
      // Loaded only when needed; a revocation problem never blocks the deletion.
      try {
        const { appleKeys, revokeAppleTokens } = await import('./apple.ts')
        const keys = appleKeys()
        if (keys) await revokeAppleTokens(appleCode, keys)
        else console.error('delete-account: Apple key secrets are not set; skipped token revocation')
      } catch (e) {
        console.error('delete-account: Apple revocation error', e)
      }
    }

    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
      { auth: { autoRefreshToken: false, persistSession: false } },
    )
    const { error: delErr } = await admin.auth.admin.deleteUser(u.user.id)
    if (delErr) { console.error('delete-account', delErr); return json({ error: GENERIC }, 500) }

    return json({ ok: true }, 200)
  } catch (e) {
    console.error('delete-account', e)
    return json({ error: GENERIC }, 400)
  }
})

function json(body: unknown, status: number) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } })
}
