import { useState } from 'react'
import { useMe } from '../../lib/queries/me'
import { useCelebrate, useCelebrations, useCoachSettings } from '../../lib/queries/celebrations'
import { coachNames, stackBadges, type Celebration } from '../../lib/celebrations'
import type { Workout } from '../../lib/types'
import { MoreIcon } from '../../components/ui/FormIcons'
import { EmojiPicker } from './EmojiPicker'

const circle = 'grid h-10 w-10 place-items-center rounded-full border border-line bg-surface2 text-[19px] leading-none transition enabled:hover:brightness-125 disabled:opacity-45'

const MAX_SENT = 5 // the server's limit for one coach on one workout

/** Emojis for a completed workout, the same as on the iPhone: each can be sent
 *  once, and ones from outside the coach's saved list join the row. */
export function CelebrateBar({ workout, athleteName }: { workout: Pick<Workout, 'id' | 'athlete_id'>; athleteName?: string }) {
  const { data: me } = useMe()
  const settings = useCoachSettings(me?.id)
  const celebrations = useCelebrations(workout.id)
  const [picking, setPicking] = useState(false)
  // Kept here, not in the mutation: a coach can send several at once.
  const [sending, setSending] = useState<string[]>([])
  const [failed, setFailed] = useState<string | null>(null)
  const send = useCelebrate(workout.id)

  if (!me || me.id === workout.athlete_id || !settings.data || !celebrations.data) return null

  const saved = settings.data.celebration_emojis
  const arrived = celebrations.data.filter((c) => c.coach_id === me.id).map((c) => c.emoji)
  const mine = new Set([...arrived, ...sending])
  const others = [...mine].filter((e) => !saved.includes(e))
  const full = mine.size >= MAX_SENT

  const pick = async (emoji: string) => {
    setPicking(false)
    if (mine.has(emoji) || full) return
    setFailed(null)
    setSending((s) => [...s, emoji])
    try { await send.mutateAsync(emoji) } catch { setFailed(emoji) }
    setSending((s) => s.filter((e) => e !== emoji))
  }

  const emojiButton = (emoji: string) => (
    <button key={emoji} disabled={mine.has(emoji) || full} onClick={() => pick(emoji)} className={circle}
      aria-label={mine.has(emoji) ? `${emoji} sent` : `Celebrate with ${emoji}`}>{emoji}</button>
  )

  return (
    <div className="mt-3">
      <div className={`relative flex flex-wrap gap-2 ${others.length > 2 ? '' : 'justify-between'}`}>
        {[...saved, ...others].map(emojiButton)}
        <button disabled={full} onClick={() => setPicking(true)} className={`${circle} text-text-mute`}
          aria-label="Choose another emoji" aria-haspopup="dialog" aria-expanded={picking}><MoreIcon className="h-[18px] w-[18px]" /></button>
        {picking && <EmojiPicker onPick={pick} onClose={() => setPicking(false)} />}
      </div>
      {failed
        ? <p role="alert" className="mt-2 text-xs text-missed">{`Couldn't send ${failed}. Try again.`}</p>
        : mine.size > 0 && <p className="mt-2 text-xs text-text-mute">{athleteName ? `Sent to ${athleteName.split(' ')[0]}` : 'Sent'}</p>}
      {celebrations.data.length > 0 && <Badges items={celebrations.data} />}
    </div>
  )
}

const badge = 'flex items-center gap-1 rounded-full border border-line bg-surface2 px-2.5 py-0.5 text-[15px]'
const MAX_BADGES = 4

function Badges({ items }: { items: Celebration[] }) {
  const [expanded, setExpanded] = useState(false)
  const all = stackBadges(items)
  const hidden = all.slice(MAX_BADGES).reduce((n, b) => n + b.count, 0)
  return (
    <>
      <div className="mt-2.5 flex flex-wrap gap-1.5">
        {(expanded ? all : all.slice(0, MAX_BADGES)).map((b) => (
          <span key={b.emoji} role="img" aria-label={b.count > 1 ? `${b.emoji}, sent by ${b.count} coaches` : b.emoji} className={badge}>
            {b.emoji}{b.count > 1 && <span className="text-xs font-semibold">{b.count}</span>}
          </span>
        ))}
        {hidden > 0 && (
          <button onClick={() => setExpanded(!expanded)} className={`${badge} text-text-mute`}
            aria-label={expanded ? 'Show fewer emojis' : `Show ${hidden} more`}>
            {expanded ? <span className="text-xs font-semibold">Less</span> : <><MoreIcon className="h-[18px] w-[18px]" /><span className="text-xs font-semibold">{hidden}</span></>}
          </button>
        )}
      </div>
      <p className="mt-1.5 text-xs text-text-mute">{`From ${coachNames(items)}`}</p>
    </>
  )
}
