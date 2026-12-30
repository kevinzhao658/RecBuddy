type Account = { created_at: string; user_metadata?: Record<string, unknown> | null }

/** A confirmed email, or a Google or Apple sign-in, stands in for the human check. */
export function isConfirmed(user: { email_confirmed_at?: string | null }): boolean {
  return !!user.email_confirmed_at
}

const FRESH_MS = 30 * 60 * 1000

/** Whether this account exists to coach, so it isn't an athlete too: created
 *  moments ago, or still registering in the iPhone app. An email sign-up leaves
 *  its coaching answers on the account until the email is confirmed; an Apple or
 *  Google one is marked until the questions are answered. */
export function isNewCoach(user: Account, hasTrained: boolean, now = Date.now()): boolean {
  const { coaching, registering } = user.user_metadata ?? {}
  return !hasTrained && (!!coaching || registering === true || now - Date.parse(user.created_at) < FRESH_MS)
}
