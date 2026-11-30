import { createClient } from 'jsr:@supabase/supabase-js@2'
import { turnstileSecret } from './turnstile.ts'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
const GENERIC = 'Sign-up failed. Please try again.'
const TITLES = ['Head Coach', 'Assistant Coach', 'Strength Coach', 'Physio']
const TURNSTILE_SECRET = turnstileSecret(Deno.env.get('TURNSTILE_SECRET_KEY'), Deno.env.get('SUPABASE_URL'))

async function captchaOk(token: string): Promise<boolean> {
  if (!TURNSTILE_SECRET) {
    console.error('coach-signup: TURNSTILE_SECRET_KEY is not set; rejecting signup')
    return false
  }
  const form = new FormData()
  form.append('secret', TURNSTILE_SECRET)
  form.append('response', token ?? '')
  const r = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', { method: 'POST', body: form })
  const out = await r.json().catch(() => ({ success: false }))
  return !!out.success
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  try {
    const { name, email, password, title, captchaToken, sso } = await req.json()
    if (sso) return await ssoSignup(req, title, captchaToken)
    if (!name || !email || !password || !TITLES.includes(title)) {
      return json({ error: 'name, email, password, and a valid title are required' }, 400)
    }
    // Verify the human-check before doing any privileged work.
    if (!(await captchaOk(captchaToken))) {
      return json({ error: 'Captcha verification failed — please try again.' }, 400)
    }
    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
      { auth: { autoRefreshToken: false, persistSession: false } },
    )
    // Do NOT auto-confirm. The user must verify ownership of this email via the
    // confirmation link (the client triggers it with auth.resend) before they
    // can sign in — this prevents creating usable accounts for unowned emails
    // (account squatting). Role is still assigned server-side below.
    const { data, error } = await admin.auth.admin.createUser({
      email, password, email_confirm: false, user_metadata: { name },
    })
    if (error) {
      // Dual-role: the email may already belong to an athlete account. Verify
      // OWNERSHIP by signing in with the submitted password, then ADD the coach
      // role (is_coach) — the athlete role is kept, roles add, never replace.
      if (/already|exists|registered/i.test(error.message)) {
        const anon = createClient(
          Deno.env.get('SUPABASE_URL')!,
          Deno.env.get('SUPABASE_ANON_KEY')!,
          { auth: { autoRefreshToken: false, persistSession: false } },
        )
        const { data: owned, error: sErr } = await anon.auth.signInWithPassword({ email, password })
        if (sErr || !owned.user) {
          return json({ error: 'An account with this email already exists — enter that account’s password to add coaching to it.' }, 400)
        }
        const { error: prErr } = await admin.from('profiles')
          .update({ is_coach: true, title }).eq('id', owned.user.id)
        if (prErr) { console.error('coach-signup promote', prErr); return json({ error: GENERIC }, 500) }
        return json({ id: owned.user.id, promoted: true }, 200)
      }
      return json({ error: error.message }, 400)
    }
    // Fresh account created via COACH signup: coach-only (the profile trigger
    // defaults new users to athlete; flip the flags to match the entry point —
    // they gain is_athlete later by redeeming an invite).
    const { error: pErr } = await admin.from('profiles')
      .update({ role: 'coach', title, is_coach: true, is_athlete: false }).eq('id', data.user!.id)
    if (pErr) {
      console.error('coach-signup profile', pErr)
      await admin.auth.admin.deleteUser(data.user!.id)
      return json({ error: GENERIC }, 500)
    }
    return json({ id: data.user!.id }, 200)
  } catch (e) {
    console.error('coach-signup', e)
    return json({ error: GENERIC }, 400)
  }
})

// Google or Apple signup: the person already signed in through the provider on
// the signup page (which created their account, as an athlete, through the
// profile trigger). Make it a coach account. A brand-new account with no
// athlete activity becomes coach-only, like an email signup; an older account
// keeps its athlete role and gains coaching (dual-role), like the password path.
const FRESH_MS = 30 * 60 * 1000

async function ssoSignup(req: Request, title: string, captchaToken: string) {
  if (!TITLES.includes(title)) return json({ error: 'a valid title is required' }, 400)
  if (!(await captchaOk(captchaToken))) {
    return json({ error: 'Captcha verification failed — please try again.' }, 400)
  }
  const caller = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_ANON_KEY')!,
    { global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } }, auth: { autoRefreshToken: false, persistSession: false } },
  )
  const { data: u, error: uErr } = await caller.auth.getUser()
  if (uErr || !u.user) return json({ error: 'Sign in with Google or Apple first.' }, 401)
  const id = u.user.id

  const admin = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { autoRefreshToken: false, persistSession: false } },
  )
  const [{ data: profile }, { count: plans }, { count: links }] = await Promise.all([
    admin.from('profiles').select('is_coach, experience_level, primary_goal').eq('id', id).single(),
    admin.from('plans').select('athlete_id', { count: 'exact', head: true }).eq('athlete_id', id),
    admin.from('coach_athlete').select('athlete_id', { count: 'exact', head: true }).eq('athlete_id', id),
  ])
  if (!profile) return json({ error: GENERIC }, 500)
  const fresh = Date.now() - new Date(u.user.created_at).getTime() < FRESH_MS
    && !plans && !links && !profile.experience_level && !profile.primary_goal
  const update = fresh
    ? { role: 'coach', title, is_coach: true, is_athlete: false }
    : { title, is_coach: true }
  const { error } = await admin.from('profiles').update(update).eq('id', id)
  if (error) { console.error('coach-signup sso', error); return json({ error: GENERIC }, 500) }
  return json({ id, promoted: !fresh }, 200)
}

function json(body: unknown, status: number) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } })
}
