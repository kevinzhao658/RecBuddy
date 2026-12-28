import { useEffect, useRef } from 'react'
import { firstEmoji } from '../../lib/celebrations'

const COMMON = ['🎉', '🔥', '👏', '💪', '🏆', '🚀', '⭐️', '💯', '🙌', '👟', '🏃', '⚡️', '❤️', '😍', '🥳', '😎', '🤩', '👑', '🥇', '💥', '🌟', '👍', '🎯', '🍾']

/** A short list plus a box for anything else: browsers can't open an emoji keyboard. */
export function EmojiPicker({ onPick, onClose }: { onPick: (emoji: string) => void; onClose: () => void }) {
  const first = useRef<HTMLButtonElement>(null)
  useEffect(() => { first.current?.focus() }, [])
  return (
    <>
      <div className="fixed inset-0 z-10" onClick={onClose} />
      <div role="dialog" aria-label="Choose another emoji" onKeyDown={(e) => { if (e.key === 'Escape') onClose() }}
        className="absolute right-0 top-12 z-20 w-[252px] rounded-[14px] border border-line bg-surface p-2.5 shadow-2xl">
        <div className="grid grid-cols-6 gap-0.5">
          {COMMON.map((e, i) => (
            <button key={e} ref={i === 0 ? first : undefined} onClick={() => onPick(e)} aria-label={e}
              className="h-9 rounded-lg text-xl transition hover:bg-surface2">{e}</button>
          ))}
        </div>
        <input aria-label="Type or paste another emoji" placeholder="Type or paste another emoji"
          onChange={(ev) => { const e = firstEmoji(ev.target.value); if (e) onPick(e) }}
          className="mt-2 w-full rounded-[9px] border border-line bg-surface2 px-2.5 py-1.5 text-[13px] text-text placeholder:text-text-faint" />
      </div>
    </>
  )
}
