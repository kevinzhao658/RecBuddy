// Renews the Apple "client secret" that coach web's Sign in with Apple needs.
// Apple lets the secret live at most ~6 months, so this has to be re-run
// before it expires (the current one expires 2027-05-29). The iOS app's
// native Apple sign-in doesn't use it.
//
// The secret is an ES256 JWT signed with the Sign in with Apple key (.p8,
// Key ID KM295D926V, kept in the password manager).
//
//   npm run apple:secret -- --key ~/AuthKey_KM295D926V.p8
//       prints the new secret and its expiry date
//   npm run apple:secret -- --key ~/AuthKey_KM295D926V.p8 --apply
//       also saves it to the dev and prod Supabase projects (needs
//       SUPABASE_ACCESS_TOKEN, a Supabase personal access token)
//
// Without --key, the key's contents come from APPLE_SIWA_KEY. The monthly
// "Renew Apple sign-in secret" workflow runs it that way, so nobody has to.
import { createPrivateKey, sign } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { homedir } from 'node:os'

const TEAM_ID = 'R2D2PYP37U'
const KEY_ID = 'KM295D926V'
const SERVICES_ID = 'app.recbuddy.web'
const PROJECTS = { dev: 'bawezljwxehadmkjeydw', prod: 'dclxyvtxwibtilnatyqp' }
const LIFETIME_DAYS = 180 // Apple's limit is 6 months

function fail() {
  process.exitCode = 1
}

async function main() {
  const args = process.argv.slice(2)
  const keyPath = args.includes('--key') ? args[args.indexOf('--key') + 1]?.replace(/^~/, homedir()) : undefined
  const keyPem = keyPath ? readFileSync(keyPath, 'utf8') : process.env.APPLE_SIWA_KEY
  if (!keyPem) {
    console.error('Usage: npm run apple:secret -- --key <path to AuthKey_KM295D926V.p8> [--apply], or set APPLE_SIWA_KEY.')
    return fail()
  }

  const b64 = (v: unknown) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url')
  const now = Math.floor(Date.now() / 1000)
  const exp = now + LIFETIME_DAYS * 86400
  const input = `${b64({ alg: 'ES256', kid: KEY_ID })}.${b64({
    iss: TEAM_ID, iat: now, exp, aud: 'https://appleid.apple.com', sub: SERVICES_ID,
  })}`
  const signature = sign('sha256', Buffer.from(input), {
    key: createPrivateKey(keyPem), dsaEncoding: 'ieee-p1363',
  })
  const secret = `${input}.${signature.toString('base64url')}`
  const expires = new Date(exp * 1000).toISOString().slice(0, 10)

  // Apple answers a dummy code with invalid_grant when the secret is valid,
  // and with invalid_client when it isn't.
  const check = await fetch('https://appleid.apple.com/auth/token', {
    method: 'POST',
    body: new URLSearchParams({ client_id: SERVICES_ID, client_secret: secret, code: 'dummy', grant_type: 'authorization_code' }),
  }).then((r) => r.json() as Promise<{ error?: string }>)
  if (check.error !== 'invalid_grant') {
    console.error(`Apple rejected the new secret (${check.error}). Check the key file and IDs.`)
    return fail()
  }

  if (!args.includes('--apply')) {
    console.log(secret)
    console.error(`Apple accepted it. It expires ${expires}.`)
    return
  }

  const token = process.env.SUPABASE_ACCESS_TOKEN
  if (!token) {
    console.error('Set SUPABASE_ACCESS_TOKEN to save the secret to Supabase.')
    return fail()
  }
  for (const [name, ref] of Object.entries(PROJECTS)) {
    const res = await fetch(`https://api.supabase.com/v1/projects/${ref}/config/auth`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ external_apple_secret: secret }),
    })
    if (!res.ok) {
      console.error(`Couldn't save it to ${name} (${res.status}).`)
      return fail()
    }
    console.error(`Saved to ${name}.`)
  }
  console.error(`Done. The new secret expires ${expires}; renew it again before then.`)
}

main().catch((e) => {
  console.error(e instanceof Error ? e.message : e)
  fail()
})
