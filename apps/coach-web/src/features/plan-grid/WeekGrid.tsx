import { useDraggable, useDroppable } from '@dnd-kit/core'
import type { Workout, Actual } from '../../lib/types'
import { DayCard } from './DayCard'
import { ExtraActivityCard } from './ExtraActivityCard'
import { WorkoutSliver } from './WorkoutSliver'
import { DOW, weekDates, fmtShortDate, todayISO } from '../../lib/week'

// The top-of-stack card is always this tall — the same height a lone workout
// has always had, so adding a second workout never shrinks the headline card.
const CARD_H = 'h-24'

/** One workout card, individually draggable (id `w:<workoutId>`). Drag needs
 *  permission to change this workout; copying needs only edit access. Fixed height + a raised z-index so the
 *  workouts behind it read as tabs poking out from underneath. */
function DraggableWorkout({ workout, selected, canEdit, onClick, onCopy }: {
  workout: Workout; selected: boolean; canEdit: boolean; onClick: () => void; onCopy: () => void
}) {
  const canMove = canEdit && workout.can_edit_workout
  const drag = useDraggable({ id: `w:${workout.id}`, disabled: !canMove })
  return (
    <div ref={drag.setNodeRef} {...(canMove ? { ...drag.attributes, ...drag.listeners } : {})} className={`relative z-10 shrink-0 ${CARD_H}`}>
      <DayCard workout={workout} selected={selected} canEdit={canEdit} onClick={onClick} onCopy={onCopy} />
    </div>
  )
}

function DayCell({ date, dow, workouts, selectedId, canEdit, onSelectWorkout, onCopy, canPaste, onPaste, extras, onSelectExtra }: {
  date: string; dow: string; workouts: Workout[]; selectedId: string | null; canEdit: boolean
  onSelectWorkout: (date: string, id: string | null) => void
  onCopy: (w: Workout) => void; canPaste: boolean; onPaste: (d: string) => void; extras: Actual[]
  onSelectExtra?: (a: Actual) => void
}) {
  // Read-only coaches can't drop cards.
  const drop = useDroppable({ id: date, disabled: !canEdit })
  const isToday = date === todayISO()
  return (
    <div className="flex flex-col">
      {/* Fixed-height, single-line header so every card starts at the same Y */}
      <div className="mb-2 flex h-5 items-center gap-1.5 overflow-hidden whitespace-nowrap px-1">
        {isToday
          ? <span className="rounded-[5px] bg-text px-1 py-px text-[9px] font-bold uppercase leading-none tracking-wide text-bg">Today</span>
          : <span className="text-[11px] font-semibold uppercase tracking-[0.06em] text-text-mute">{dow}</span>}
        <span className="font-num text-[10px] tabular-nums text-text-faint">{fmtShortDate(date)}</span>
      </div>
      <div ref={drop.setNodeRef}
        className={`flex min-h-[128px] flex-1 flex-col rounded-[14px] transition ${isToday ? 'ring-2 ring-text' : ''} ${drop.isOver ? '-translate-y-0.5 ring-2 ring-accent shadow-[0_0_22px_rgba(173,255,47,0.35)]' : ''}`}>
        {workouts.length === 0 && extras.length === 0 ? (
          canEdit ? (
            // Empty day — the add card fills the cell.
            <div className="rb-card rb-card-sm flex flex-1 flex-col items-center justify-center gap-1.5 rounded-[14px] border-dashed text-text-faint">
              {canPaste && (
                <button aria-label="Paste workout" onClick={(e) => { e.stopPropagation(); onPaste(date) }}
                  className="text-xs text-accent hover:brightness-110">Paste</button>
              )}
              <button aria-label="Add workout" onClick={(e) => { e.stopPropagation(); onSelectWorkout(date, null) }}
                className="text-sm hover:text-text">＋ Add</button>
            </div>
          ) : (
            // Read-only + empty: a plain blank cell (blank != rest).
            <div className="rb-card rb-card-sm flex flex-1 items-center justify-center rounded-[14px] border-dashed text-xs text-text-faint" aria-hidden>—</div>
          )
        ) : (
          <>
            {/* Stacked day: the selected workout (or the first) is the full,
                fixed-height headline card; the rest poke out from behind it as
                tabs, so a busy day grows a little instead of shrinking the card. */}
            {workouts.length > 0 && (() => {
              const active = workouts.find((w) => w.id === selectedId) ?? workouts[0]
              const rest = workouts.filter((w) => w.id !== active.id)
              return (
                <div className="flex flex-col">
                  <DraggableWorkout key={active.id} workout={active} selected={active.id === selectedId} canEdit={canEdit}
                    onClick={() => onSelectWorkout(date, active.id)} onCopy={() => onCopy(active)} />
                  {rest.map((w, i) => (
                    // Tucked up under the card/tab above (zIndex descends so each
                    // layer sits behind the previous), leaving just a tab showing.
                    <div key={w.id} className="relative -mt-2" style={{ zIndex: rest.length - i }}>
                      <WorkoutSliver workout={w} onClick={() => onSelectWorkout(date, w.id)} />
                    </div>
                  ))}
                </div>
              )
            })()}
            {/* Off-plan extras render as first-class cards in the same flow —
                candidate-card height, above the add sliver, never beneath it. */}
            {extras.map((a, i) => (
              <div key={a.id} className={`h-24 shrink-0 ${workouts.length > 0 || i > 0 ? 'mt-1.5' : ''}`}>
                <ExtraActivityCard actual={a} onClick={onSelectExtra ? () => onSelectExtra(a) : undefined} />
              </div>
            ))}
            {/* Slim sliver so a single workout keeps the card; add another below. Edit coaches only. */}
            {canEdit && (
              <div className="mt-1.5 flex shrink-0 items-center gap-1">
                {canPaste && (
                  <button aria-label="Paste workout" onClick={(e) => { e.stopPropagation(); onPaste(date) }}
                    className="rounded-[8px] border border-dashed border-line px-2 py-1 text-[11px] leading-none text-accent hover:brightness-110">Paste</button>
                )}
                <button aria-label="Add workout" onClick={(e) => { e.stopPropagation(); onSelectWorkout(date, null) }}
                  className="flex-1 rounded-[8px] border border-dashed border-line py-1 text-center text-[11px] leading-none text-text-faint transition hover:border-text-mute hover:text-text-mute">＋ Add</button>
              </div>
            )}
          </>
        )}
      </div>
    </div>
  )
}

export function WeekGrid({ monday, week, selectedId, onSelectWorkout, onCopy, canPaste, onPaste, canEdit = true, extras, onSelectExtra }: {
  monday: string; week: Workout[][]; selectedId: string | null
  onSelectWorkout: (date: string, id: string | null) => void; onCopy: (w: Workout) => void
  canPaste: boolean; onPaste: (date: string) => void; canEdit?: boolean; extras?: Record<string, Actual[]>
  onSelectExtra?: (a: Actual) => void
}) {
  const dates = weekDates(monday)
  return (
    // items-start so a day that gains a second workout grows on its own —
    // the rest keep the base height instead of stretching to match the tallest.
    <div className="grid grid-cols-1 items-start gap-2 md:grid-cols-7 md:gap-3">
      {dates.map((date, i) => (
        <DayCell key={date} date={date} dow={DOW[i]} workouts={week[i] ?? []} selectedId={selectedId} canEdit={canEdit}
          onSelectWorkout={onSelectWorkout} onCopy={onCopy} canPaste={canPaste} onPaste={onPaste} extras={extras?.[date] ?? []} onSelectExtra={onSelectExtra} />
      ))}
    </div>
  )
}
