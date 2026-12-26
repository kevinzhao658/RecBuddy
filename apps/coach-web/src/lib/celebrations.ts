/** One emoji a coach sent for a completed workout. */
export interface Celebration { emoji: string; coach_id: string; coach_name: string; created_at: string }
export interface Badge { emoji: string; count: number }

/** Matching emojis grouped with a count: most sent first, ties by earliest.
 *  `items` come from the server oldest first. */
export function stackBadges(items: Celebration[]): Badge[] {
  const counts = new Map<string, number>()
  for (const { emoji } of items) counts.set(emoji, (counts.get(emoji) ?? 0) + 1)
  return [...counts].map(([emoji, count]) => ({ emoji, count })).sort((a, b) => b.count - a.count)
}

const LIST = new Intl.ListFormat('en-US')
/** "Dani, Marcus, and Lena", each coach once. */
export function coachNames(items: Celebration[]): string {
  return LIST.format(new Map(items.map((c) => [c.coach_id, c.coach_name])).values())
}

const SEGMENTS = new Intl.Segmenter(undefined, { granularity: 'grapheme' })
// Shown as an emoji by default, or made one by U+FE0F (so ❤️ counts and © doesn't).
const EMOJI = /\p{Emoji_Presentation}|\p{Extended_Pictographic}\uFE0F|\p{Regional_Indicator}{2}/u
/** The first whole emoji in some text. The server has the final say. */
export function firstEmoji(text: string): string | null {
  for (const { segment } of SEGMENTS.segment(text)) if (EMOJI.test(segment)) return segment
  return null
}
