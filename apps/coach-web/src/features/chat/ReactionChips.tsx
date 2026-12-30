import type { ReactionSummary } from '../../lib/reactions'

/** Chips under a message: the reactions people have used, with counts. They're
 *  labels only; reacting and un-reacting happen in the press-and-hold menu. */
export function ReactionChips({ items }: { items: ReactionSummary[] }) {
  if (!items.length) return null
  return (
    <div className="mt-1 flex flex-wrap gap-1">
      {items.map((c) => (
        <span key={c.kind} role="img" aria-label={`${c.label}, ${c.count}: ${c.names.join(', ')}`} title={c.names.join(', ')}
          className={`inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-xs
            ${c.mine ? 'border-accent bg-accent/10 text-text' : 'border-line bg-surface2 text-text-mute'}`}>
          <span aria-hidden>{c.emoji}</span>
          <span className="font-num" aria-hidden>{c.count}</span>
        </span>
      ))}
    </div>
  )
}
