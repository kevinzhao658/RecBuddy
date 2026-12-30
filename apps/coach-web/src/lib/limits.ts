/** The most characters each field takes. The database enforces the same
 *  numbers (text_limits migration), and so does the iPhone app (TextLimit). */
export const LIMITS = {
  workoutTitle: 35, // one line on the smallest iPhone
  raceName: 40,
  chatName: 40,
  personName: 50,
  organization: 50,
  bio: 300,
  website: 200,
  stepName: 40,
  stepDetail: 100,
  note: 1000,
  message: 4000,
} as const
export const MAX_STEPS = 30
/** Typed only on the website; the iPhone uses dials. */
export const MAX_GOAL_TIME = 20
