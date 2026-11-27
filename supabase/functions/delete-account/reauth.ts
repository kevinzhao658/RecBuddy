// Re-verification for accounts without a password (Google or Apple sign-in).
// The caller proves it's them by signing in again just before deleting. The
// proof is the `amr` claim in their access token: each entry records a sign-in
// method and when it ran for THIS session. Refreshing a token keeps the old
// timestamps, so an old or stolen session can't pass.

export const REAUTH_WINDOW_S = 10 * 60

type Amr = { method?: string; timestamp?: number }

/** Decode a JWT's payload without verifying it. The platform (verify_jwt) and
 *  auth.getUser have already checked the signature before this runs. */
export function jwtPayload(token: string): Record<string, unknown> | null {
  const part = token.split('.')[1]
  if (!part) return null
  try {
    const b64 = part.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(part.length / 4) * 4, '=')
    return JSON.parse(atob(b64))
  } catch {
    return null
  }
}

/** True when the session signed in within the window (seconds since epoch). */
export function signedInRecently(payload: Record<string, unknown> | null, nowS: number, windowS = REAUTH_WINDOW_S): boolean {
  const amr = Array.isArray(payload?.amr) ? (payload!.amr as Amr[]) : []
  const latest = Math.max(0, ...amr.map((a) => (typeof a?.timestamp === 'number' ? a.timestamp : 0)))
  return latest > 0 && nowS - latest <= windowS && latest <= nowS + 60
}
