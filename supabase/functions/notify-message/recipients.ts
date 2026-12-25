// Pure push-routing helpers (no Deno APIs), shared by the notify-* functions and unit-tested with vitest in supabase/tests.

export type ThreadInfo = { kind: string; athlete_id: string | null; title: string | null }
export type Member = { user_id: string; status: string }
export type Alert = { title: string; body: string }

/** Who gets a push for a new message.
 *  team: the athlete and their linked coaches, except the sender.
 *  chat: every active member except the sender. */
export function recipients(thread: ThreadInfo, members: Member[], fromUserId: string, coachIds: string[]): string[] {
  if (thread.kind === 'team') {
    if (!thread.athlete_id) return []
    // A set, because people can coach themselves.
    return [...new Set([thread.athlete_id, ...coachIds])].filter((id) => id !== fromUserId)
  }
  return members.filter((m) => m.status === 'active' && m.user_id !== fromUserId).map((m) => m.user_id)
}

/** A named group shows its name as the title and prefixes the sender. */
export function chatAlert(thread: ThreadInfo, senderName: string, base: Alert): Alert {
  if (thread.kind === 'chat' && thread.title) {
    return { title: thread.title, body: `${senderName}: ${base.body}` }
  }
  return base
}

/** Only a brand-new reaction pushes. Kind switches and re-reacts after an
 *  un-react are UPDATEs, so toggling can't spam the author. */
export function isPushableReactionEvent(type: string | undefined, kind: string | null | undefined): boolean {
  return type === 'INSERT' && !!kind
}

const EMOJI: Record<string, string> = { like: '👍', emphasize: '‼️', question: '❓', laugh: '😂', congrats: '🎉' }

export function reactionAlert(reactorName: string, kind: string): Alert {
  return { title: reactorName, body: `${EMOJI[kind] ?? '👍'} your message` }
}

/** Whether a reaction should push to the message's author: not for their own
 *  reaction, not from someone they blocked, and in a chat only while the
 *  author can still read the thread (active chat member, or the athlete/a
 *  current coach on a team thread). */
export function notifyReactionAuthor(p: {
  kind: string; authorStatus: string | null; author: string; reactor: string
  authorBlockedReactor: boolean
  /** team threads: the author is the athlete or still on their team (and not blocked by them) */
  authorCanRead: boolean
}): boolean {
  if (p.author === p.reactor || p.authorBlockedReactor) return false
  return p.kind === 'team' ? p.authorCanRead : p.authorStatus === 'active'
}

export function celebrationAlert(coachName: string, emoji: string, workoutTitle: string): Alert {
  return { title: `${emoji} ${coachName.trim().split(/\s+/)[0]} celebrated your ${workoutTitle}`, body: '' }
}

/** A coach can send several emojis for one workout. Only their first pushes. */
export function isFirstCelebration(record: { id: string }, earliestId: string | null): boolean {
  return record.id === earliestId
}

/** Pushes about a conversation group by it and offer a reply. Others carry
 *  only `extra`, which tells the app what to open. */
export function pushPayload(alert: Alert, threadId: string | null, messageId: string | null, extra: Record<string, string> = {}) {
  if (!threadId) return { aps: { alert, sound: 'default' }, ...extra }
  return {
    aps: { alert, sound: 'default', 'thread-id': threadId, category: 'COACH_MESSAGE' },
    thread_id: threadId, message_id: messageId, ...extra,
  }
}
