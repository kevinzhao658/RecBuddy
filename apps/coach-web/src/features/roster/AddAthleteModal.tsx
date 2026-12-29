import { LIMITS, MAX_GOAL_TIME } from '../../lib/limits'
import { useState, useEffect } from 'react'
import { Modal } from '../../components/ui/Modal'
import { Button } from '../../components/ui/Button'
import { useCreateInvite } from '../../lib/queries/invites'
import { AddExistingAthlete } from './AddExistingAthlete'

const RACES: { label: string; dist: string }[] = [
  { label: '5K', dist: '3.1 mi' },
  { label: '10K', dist: '6.2 mi' },
  { label: 'Half Marathon', dist: '13.1 mi' },
  { label: 'Marathon', dist: '26.2 mi' },
]
const field = 'rounded-[10px] border border-line bg-surface2 px-3 py-2.5 text-text placeholder:text-text-faint focus:border-text-mute focus:outline-none'
const eyebrow = 'mb-1 block text-[11px] font-semibold text-text-faint'

export function AddAthleteModal({ open, onClose }: { open: boolean; onClose: () => void }) {
  const [mode, setMode] = useState<'new' | 'existing'>('new')
  const [name, setName] = useState('')
  const [race, setRace] = useState('')
  const [dist, setDist] = useState('')
  const [date, setDate] = useState('')
  const [time, setTime] = useState('')
  const [start, setStart] = useState('')
  const [code, setCode] = useState<string | null>(null)
  const create = useCreateInvite()

  // Reset internal state on close so reopening starts fresh (avoids showing a
  // previously-generated code when reopened, incl. when closed via the backdrop).
  useEffect(() => {
    if (!open) { setMode('new'); setCode(null); setName(''); setRace(''); setDist(''); setDate(''); setTime(''); setStart('') }
  }, [open])

  const submit = () => create.mutate(
    { athleteName: name, goalRace: race, goalDistance: dist, goalDate: date, goalTime: time, startDate: start },
    { onSuccess: setCode },
  )

  return (
    <Modal open={open} onClose={onClose}>
      <h3 className="mb-3 font-display text-xl font-bold">Add athlete</h3>

      {/* New (invite a code) vs Existing (search someone already on RecBuddy).
          Hidden once a code is generated — that view is a terminal confirmation. */}
      {!code && (
        <div className="mb-4 inline-flex rounded-[10px] bg-surface2 p-1">
          {([['new', 'Invite new'], ['existing', 'Add existing']] as const).map(([val, label]) => (
            <button key={val} onClick={() => setMode(val)}
              className={`rounded-[8px] px-4 py-1.5 text-sm transition ${mode === val ? 'bg-surface font-semibold text-text shadow-sm' : 'font-medium text-text-faint hover:text-text'}`}>
              {label}
            </button>
          ))}
        </div>
      )}

      {mode === 'existing' && !code ? (
        <AddExistingAthlete onAdded={onClose} />
      ) : code ? (
        <div className="flex flex-col gap-3">
          <p className="text-text-mute">Share this invite code with {name || 'your athlete'}:</p>
          <code className="rb-surface2 rounded-[10px] p-3 text-center font-num text-3xl tracking-[0.2em] text-accent">{code}</code>
          <p className="text-xs text-text-faint">They’ll redeem it in the RecBuddy app — their goal{race ? ` (${race})` : ''} is prefilled into a fresh plan. The code works for 14 days.</p>
          <Button onClick={onClose}>Done</Button>
        </div>
      ) : (
        <div className="flex flex-col gap-3">
          <p className="mb-1 text-sm text-text-mute">Set their goal race now and it’s waiting the moment they join.</p>

          <div>
            <span className={eyebrow}>Athlete name</span>
            <input aria-label="Athlete name" maxLength={LIMITS.personName} value={name} onChange={(e) => setName(e.target.value)} placeholder="Jordan Lee" className={`${field} w-full`} />
          </div>

          <div>
            <span className={eyebrow}>Goal race <span className="normal-case text-text-faint">(optional)</span></span>
            <input aria-label="Goal race" maxLength={LIMITS.raceName} value={race} onChange={(e) => setRace(e.target.value)} placeholder="Riverside Half Marathon" className={`${field} w-full`} />
          </div>

          <div className="flex gap-2">
            <div className="flex-1">
              <span className={eyebrow}>Training starts</span>
              <input aria-label="Training start date" type="date" value={start} onChange={(e) => setStart(e.target.value)} className={`${field} w-full font-num`} />
            </div>
            <div className="flex-1">
              <span className={eyebrow}>Race date</span>
              <input aria-label="Goal date" type="date" value={date} onChange={(e) => setDate(e.target.value)} className={`${field} w-full font-num`} />
            </div>
          </div>

          <div className="flex gap-2">
            <div className="flex-1">
              <span className={eyebrow}>Distance</span>
              <select aria-label="Goal distance" value={dist} onChange={(e) => setDist(e.target.value)} className={`${field} w-full`}>
                <option value="">—</option>
                {RACES.map((r) => <option key={r.dist} value={r.dist}>{r.label}</option>)}
              </select>
            </div>
            <div className="flex-1">
              <span className={eyebrow}>Goal time <span className="normal-case text-text-faint">(optional)</span></span>
              <input aria-label="Goal time" maxLength={MAX_GOAL_TIME} value={time} onChange={(e) => setTime(e.target.value)} placeholder="1:48:00" className={`${field} w-full font-num`} />
            </div>
          </div>

          <Button disabled={!name || create.isPending} onClick={submit}>
            {create.isPending ? 'Generating…' : 'Generate invite code'}
          </Button>
        </div>
      )}
    </Modal>
  )
}
