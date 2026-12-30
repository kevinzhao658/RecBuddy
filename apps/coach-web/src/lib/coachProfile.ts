import type { Specialty } from './specialties'

/** What a coach answers at sign-up and edits in Settings, as typed. */
export interface CoachProfile { specialties: Specialty[]; organization: string; website: string; bio: string; listed: boolean }

/** The full address, null when blank, or undefined when it isn't one. */
export function websiteUrl(typed: string): string | null | undefined {
  const t = typed.trim()
  if (!t) return null
  const url = /^https?:\/\//i.test(t) ? t : `https://${t}`
  return /^https?:\/\/[^\s/]+\.[^\s]+$/i.test(url) && !t.includes('@') && url.length <= 200 ? url : undefined
}

/** Why it can't be saved yet, or null. */
export function coachProfileProblem(p: CoachProfile): string | null {
  return websiteUrl(p.website) === undefined ? 'Check the website address. It should look like yourclub.com.' : null
}
