import type { Workout } from './types'

/** "Planned by Dani Brooks" or "Added by Maya". Null for workouts with no
 *  recorded creator, or whose creator deleted their account. */
export function creatorLabel(w: Pick<Workout, 'created_by_coach' | 'created_by_name'>): string | null {
  if (!w.created_by_name) return null
  return `${w.created_by_coach ? 'Planned' : 'Added'} by ${w.created_by_name}`
}
