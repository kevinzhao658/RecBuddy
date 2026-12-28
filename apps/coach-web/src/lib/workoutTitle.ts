import type { WorkoutType } from './types'

const DEFAULT_TITLE: Record<WorkoutType, string> = {
  easy: 'Easy Run', long: 'Long Run', speed: 'Intervals', tempo: 'Tempo Run', recovery: 'Recovery Run',
  cross: 'Cross Training', rest: 'Rest Day', race: 'Race', other: 'Other',
}

/** The title a workout gets until someone writes their own. The iPhone app uses the same names. */
export const defaultTitle = (type: WorkoutType): string => DEFAULT_TITLE[type]

/** The title follows the type, unless someone typed their own. */
export function titleAfterTypeChange(title: string, from: WorkoutType, to: WorkoutType): string {
  const t = title.trim()
  return t === '' || t === defaultTitle(from) ? defaultTitle(to) : title
}
