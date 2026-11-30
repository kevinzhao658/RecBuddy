// Revoke a person's Sign in with Apple tokens when they delete their account,
// as App Store guideline 5.1.1(v) requires. The iOS app sends a fresh
// authorization code from the deletion re-verification; we trade it for a
// refresh token and revoke that.
import { importPKCS8, SignJWT } from 'npm:jose@5.9.6'

const APPLE = 'https://appleid.apple.com'

type AppleKeys = { teamId: string; keyId: string; privateKey: string; clientId: string }

export function appleKeys(): AppleKeys | null {
  const teamId = Deno.env.get('APPLE_TEAM_ID')
  const keyId = Deno.env.get('APPLE_KEY_ID')
  const privateKey = Deno.env.get('APPLE_PRIVATE_KEY')?.replace(/\\n/g, '\n')
  const clientId = Deno.env.get('APPLE_CLIENT_ID') ?? 'app.recbuddy.athlete'
  if (!teamId || !keyId || !privateKey) return null
  return { teamId, keyId, privateKey, clientId }
}

async function clientSecret(k: AppleKeys): Promise<string> {
  const key = await importPKCS8(k.privateKey, 'ES256')
  return await new SignJWT({})
    .setProtectedHeader({ alg: 'ES256', kid: k.keyId })
    .setIssuer(k.teamId)
    .setIssuedAt()
    .setExpirationTime('5m')
    .setAudience(APPLE)
    .setSubject(k.clientId)
    .sign(key)
}

/** Best effort: returns whether Apple accepted the revocation. */
export async function revokeAppleTokens(code: string, k: AppleKeys): Promise<boolean> {
  const secret = await clientSecret(k)
  const tokenRes = await fetch(`${APPLE}/auth/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: k.clientId, client_secret: secret, code, grant_type: 'authorization_code' }),
  })
  const tokens = await tokenRes.json().catch(() => ({}))
  const token = tokens.refresh_token ?? tokens.access_token
  if (!tokenRes.ok || !token) {
    console.error('delete-account: Apple code exchange failed', tokenRes.status, tokens.error)
    return false
  }
  const revokeRes = await fetch(`${APPLE}/auth/revoke`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      client_id: k.clientId,
      client_secret: secret,
      token,
      token_type_hint: tokens.refresh_token ? 'refresh_token' : 'access_token',
    }),
  })
  if (!revokeRes.ok) console.error('delete-account: Apple revoke failed', revokeRes.status)
  return revokeRes.ok
}
