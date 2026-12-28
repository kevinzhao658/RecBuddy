import { useState } from 'react'
import type { Workout } from '../../lib/types'
import { fmtShortDate } from '../../lib/week'
import { defaultTitle } from '../../lib/workoutTitle'
import { creatorLabel } from '../../lib/workoutCreator'
import { Button } from '../../components/ui/Button'
import { WorkoutFields } from '../../components/ui/WorkoutFields'
import type { WorkoutDraft } from '../../lib/queries/plan'

const WEEKDAY = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']

function eyebrow(iso: string) {
  const dt = new Date(iso + 'T00:00:00Z')
  if (isNaN(dt.getTime())) return iso
  return `${WEEKDAY[dt.getUTCDay()]} · ${fmtShortDate(iso)}`
}

export function WorkoutEditor({ date, workout, onSave, onClear, onShare, canDelete, saving = false, readOnly = false, readOnlyNote = 'You have view-only access to this athlete.' }: {
  date: string; workout: Workout | null; onSave: (d: WorkoutDraft) => void; onClear: () => void
  onShare?: (changed: boolean, draft: WorkoutDraft) => void
  /** True when editing an existing workout — shows the "Delete workout" button. */
  canDelete?: boolean
  /** A save or delete is running: pressing again would add a second workout. */
  saving?: boolean
  /** This coach can't change this workout: fields disabled, no save/delete/share. */
  readOnly?: boolean
  /** Why it's read-only. */
  readOnlyNote?: string
}) {
  // Time-based types (cross/other) never carry dist/pace — nulling them here
  // also scrubs phantom values legacy rows saved before the fields were hidden.
  const timeBased = workout?.type === 'cross' || workout?.type === 'other'
  const [d, setD] = useState<WorkoutDraft>(() => ({
    type: workout?.type ?? 'easy', title: workout?.title ?? defaultTitle('easy'),
    dist: workout ? (timeBased ? null : workout.dist) : 4,
    pace: workout ? (timeBased ? null : workout.pace) : '9:30/mi',
    est_minutes: workout?.est_minutes ?? null, dur: workout?.dur ?? null,
    note: workout?.note ?? '', sets: workout?.sets ?? [],
  }))
  const set = (patch: Partial<WorkoutDraft>) => setD({ ...d, ...patch })
  // Has the coach edited the saved workout? Drives the share button's emphasis.
  const changed = !!workout && (
    d.type !== workout.type || d.title !== workout.title || d.dist !== workout.dist ||
    d.pace !== workout.pace || (d.note ?? '') !== (workout.note ?? '') ||
    d.est_minutes !== workout.est_minutes || d.dur !== workout.dur ||
    JSON.stringify(d.sets) !== JSON.stringify(workout.sets)
  )

  const creator = workout && creatorLabel(workout)

  return (
    <aside className="rb-surface flex h-full w-80 shrink-0 flex-col border-l border-line">
      <div className="flex flex-1 flex-col gap-3 overflow-y-auto p-4">
        <div className="flex items-start justify-between gap-2">
          <div>
            <p className="text-[11px] font-semibold text-accent">{!workout ? 'New workout' : readOnly ? 'Workout' : 'Edit day'}</p>
            <p className="font-display text-lg font-bold tracking-tight text-text">{eyebrow(date)}</p>
            {creator && <p className="mt-0.5 text-xs text-text-mute">{creator}</p>}
          </div>
          {onShare && !readOnly && (
            <button onClick={() => onShare(changed, d)}
              className={`mt-0.5 shrink-0 rounded-[9px] border px-2 py-1 text-xs font-semibold transition ${
                changed ? 'rb-glow border-accent bg-accent/10 text-accent' : 'border-line text-text-mute hover:border-text-mute hover:text-text'}`}>
              ↗ {changed ? 'Share changes in chat' : 'Share to chat'}
            </button>
          )}
        </div>

        <WorkoutFields draft={d} onChange={set} disabled={readOnly} />
      </div>

      {readOnly ? (
        <p className="border-t border-line p-4 text-center text-sm text-text-mute">{readOnlyNote}</p>
      ) : (
        <div className="flex gap-2 border-t border-line p-4">
          {canDelete && (
            <button onClick={onClear} disabled={saving} className="flex-1 disabled:opacity-50 rounded-[12px] border border-missed/40 px-5 py-2.5 text-sm font-semibold text-missed transition hover:border-missed/60 hover:bg-missed/10">Delete workout</button>
          )}
          <Button onClick={() => onSave({ ...d, title: d.title.trim() || defaultTitle(d.type) })} disabled={saving} className="flex-1">{saving ? 'Saving…' : 'Done'}</Button>
        </div>
      )}
    </aside>
  )
}
