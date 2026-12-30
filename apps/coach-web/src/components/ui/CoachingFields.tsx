import { LIMITS } from '../../lib/limits'
import { SPECIALTIES, type Specialty } from '../../lib/specialties'
import type { CoachProfile } from '../../lib/coachProfile'

const field = 'w-full rounded-[10px] border border-line bg-surface2 px-3 py-2 text-sm text-text placeholder:text-text-faint focus:border-text-mute focus:outline-none'
const label = 'text-[11px] font-semibold text-text-mute'

/** What someone coaches, more about them, and whether athletes can find them.
 *  Shared by sign-up and Settings. */
export function CoachingFields({ value, onChange }: { value: CoachProfile; onChange: (v: CoachProfile) => void }) {
  const set = (patch: Partial<CoachProfile>) => onChange({ ...value, ...patch })
  const toggle = (s: Specialty) =>
    set({ specialties: value.specialties.includes(s) ? value.specialties.filter((x) => x !== s) : [...value.specialties, s] })
  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-col gap-1.5" role="group" aria-label="What do you coach?">
        <span className={label}>What do you coach? Pick all that apply.</span>
        <div className="flex flex-wrap gap-2">
          {SPECIALTIES.map(({ value: s, label: name }) => {
            const on = value.specialties.includes(s)
            return (
              <button type="button" key={s} aria-pressed={on} onClick={() => toggle(s)}
                className={`rounded-[12px] border px-3.5 py-2 text-sm font-medium transition ${on ? 'border-accent bg-surface2 text-accent' : 'border-line bg-surface2 text-text-mute hover:text-text'}`}>{name}</button>
            )
          })}
        </div>
      </div>
      <label className="flex flex-col gap-1.5">
        <span className={label}>Organization (optional)</span>
        <input value={value.organization} maxLength={LIMITS.organization} onChange={(e) => set({ organization: e.target.value })} placeholder="Team, club, or gym" className={field} />
      </label>
      <label className="flex flex-col gap-1.5">
        <span className={label}>Website (optional)</span>
        <input value={value.website} maxLength={LIMITS.website} inputMode="url" autoCapitalize="none" onChange={(e) => set({ website: e.target.value })} placeholder="yourclub.com" className={field} />
      </label>
      <label className="flex flex-col gap-1.5">
        <span className={label}>Bio (optional)</span>
        <textarea value={value.bio} maxLength={LIMITS.bio} rows={3} onChange={(e) => set({ bio: e.target.value })} className={field} />
        <span className="self-end text-xs text-text-faint" aria-hidden="true">{value.bio.length}/{LIMITS.bio}</span>
      </label>
      <label className="flex cursor-pointer items-start gap-3">
        <input type="checkbox" checked={value.listed} onChange={(e) => set({ listed: e.target.checked })} className="mt-1 accent-accent" />
        <span>
          <span className="block text-sm font-medium text-text">Let athletes find me</span>
          <span className="block text-xs text-text-mute">Your name, photo, and answers here show in Find coaches. Athletes send a request, and you choose whether to accept.</span>
        </span>
      </label>
    </div>
  )
}
