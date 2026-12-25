import { useState } from 'react'
import { useTeam, useSearchCoaches, useRequestCoCoach, usePendingCoCoaches, useCancelCoCoach, useRemoveAssistant, useSetCoachPermission, useSetCoachRole, type CoachHit, type TeamMember } from '../../lib/queries/team'
import type { CoachPermission } from '../../lib/types'
import { Avatar } from '../../components/ui/Avatar'

const PERMISSIONS: CoachPermission[] = ['read', 'edit', 'admin']
const PERMISSION_LABEL: Record<CoachPermission, string> = { read: 'Read', edit: 'Edit', admin: 'Admin' }

/** Segmented Read / Edit / Admin control for one team member (head coach only). */
function PermissionControl({ value, coachName, onChange }: {
  value: CoachPermission; coachName: string; onChange: (p: CoachPermission) => void
}) {
  return (
    <div role="group" aria-label={`Permission for ${coachName}`} className="flex overflow-hidden rounded-[8px] border border-line">
      {PERMISSIONS.map((p) => (
        <button key={p} aria-label={`${PERMISSION_LABEL[p]} access for ${coachName}`} aria-pressed={value === p}
          onClick={() => value !== p && onChange(p)}
          className={`px-1.5 py-0.5 text-[10px] font-semibold transition ${
            value === p ? 'bg-accent text-on-accent' : 'text-text-mute hover:text-text'}`}>
          {PERMISSION_LABEL[p]}
        </button>
      ))}
    </div>
  )
}

/** One coach. The head coach gets controls on everyone else; other coaches see
 *  the same facts as text. */
function TeamMemberRow({ member, controls, naming, onName, onCancelName, onConfirmName, onAccess, onRemove }: {
  member: TeamMember; controls: boolean; naming: boolean
  onName: () => void; onCancelName: () => void; onConfirmName: () => void
  onAccess: (p: CoachPermission) => void; onRemove: () => void
}) {
  const name = member.coach?.name ?? 'Coach'
  const role = member.relationship === 'head' ? 'Head coach' : 'Assistant'
  return (
    <div className="py-1">
      <div className="flex items-center gap-2">
        <Avatar initials={member.coach?.initials ?? '?'} url={member.coach?.avatar_url} />
        <span className="min-w-0 flex-1 text-sm">
          <span className="block truncate">{name}</span>
          <span className="block text-xs text-text-mute">{controls ? role : `${role}, ${PERMISSION_LABEL[member.permission]} access`}</span>
        </span>
        {controls && <PermissionControl value={member.permission} coachName={name} onChange={onAccess} />}
        {controls && <button aria-label={`Remove ${name}`} onClick={onRemove} className="shrink-0 text-text-faint hover:text-text">✕</button>}
      </div>
      {controls && !naming && (
        <button aria-label={`Make ${name} head coach`} onClick={onName} className="ml-10 text-xs text-text-mute hover:text-text">Make head coach</button>
      )}
      {naming && (
        <div className="mt-1 rounded-[10px] border border-line bg-surface2 p-2.5 text-xs text-text-mute">
          <p><span className="font-semibold text-text">Make {name} the head coach?</span> You'll become an assistant with Admin access.</p>
          <div className="mt-2 flex gap-2">
            <button onClick={onCancelName} className="flex-1 rounded-[8px] border border-line py-1.5 font-semibold hover:text-text">Cancel</button>
            <button onClick={onConfirmName} className="flex-1 rounded-[8px] bg-accent py-1.5 font-semibold text-on-accent">Make head coach</button>
          </div>
        </div>
      )}
    </div>
  )
}

/** The athlete's coaches. Admin coaches can invite; only the head coach
 *  changes roles and access, or removes someone. */
export function TeamPopover({ athleteId, isAdmin, isHead = false }: { athleteId: string; isAdmin: boolean; isHead?: boolean }) {
  const [open, setOpen] = useState(false)
  const [q, setQ] = useState('')
  const [results, setResults] = useState<CoachHit[]>([])
  const team = useTeam(athleteId)
  const search = useSearchCoaches()
  const request = useRequestCoCoach(athleteId)
  const pending = usePendingCoCoaches(athleteId)
  const cancel = useCancelCoCoach(athleteId)
  const remove = useRemoveAssistant(athleteId)
  const setPermission = useSetCoachPermission(athleteId)
  const setRole = useSetCoachRole(athleteId)
  const [naming, setNaming] = useState<string | null>(null) // coach about to become head
  const canManage = isAdmin || isHead
  const refused = setPermission.error ?? setRole.error ?? remove.error
  const members = team.data ?? []
  const invited = pending.data ?? []

  const runSearch = (value: string) => {
    setQ(value)
    if (value.trim()) search.mutate(value, { onSuccess: setResults })
    else setResults([])
  }

  return (
    <div className="relative">
      <div className="flex shrink-0 items-center -space-x-2">
        {/* Cap the visible stack at 3; the rest collapse into a +N chip. */}
        {members.slice(0, 3).map((m) => <Avatar key={m.coach_id} size="team" initials={m.coach?.initials ?? '?'} url={m.coach?.avatar_url} className="ring-1 ring-line" />)}
        {members.length > 3 && (
          <span className="grid h-7 w-7 place-items-center rounded-full bg-surface2 text-[10px] font-semibold text-text-mute ring-1 ring-line md:h-9 md:w-9 md:text-xs">
            +{members.length - 3}
          </span>
        )}
        {canManage && <button aria-label="Manage coaching team" onClick={() => setOpen((o) => !o)}
          className="ml-3 grid h-7 w-7 place-items-center rounded-full border border-dashed border-line text-sm text-text-mute hover:border-text-mute hover:text-text md:h-9 md:w-9">+</button>}
      </div>
      {open && canManage && (
        <div className="rb-glass absolute right-0 z-40 mt-2 w-72 rounded-[14px] p-3">
          <div className="mb-2 font-display text-[11px] font-bold uppercase tracking-[0.18em] text-text-mute">Coaching team</div>
          {members.map((m) => (
            <TeamMemberRow key={m.coach_id} member={m} controls={isHead && m.relationship === 'assistant'}
              naming={naming === m.coach_id} onName={() => setNaming(m.coach_id)} onCancelName={() => setNaming(null)}
              onConfirmName={() => setRole.mutate({ coachId: m.coach_id, role: 'head' }, { onSuccess: () => setNaming(null) })}
              onAccess={(permission) => setPermission.mutate({ coachId: m.coach_id, permission })}
              onRemove={() => remove.mutate(m.coach_id)} />
          ))}
          {refused && <p role="alert" className="py-1 text-xs text-missed">{refused.message}</p>}
          {invited.map((p) => (
            <div key={p.id} className="flex items-center gap-2 py-1 opacity-70">
              <Avatar initials={p.initials} url={p.avatar_url} />
              <span className="min-w-0 flex-1 text-sm">
                <span className="block truncate">{p.name}</span>
                <span className="block text-xs text-text-mute">Invited · waiting for them to accept</span>
              </span>
              <button aria-label={`Withdraw invite to ${p.name}`} onClick={() => cancel.mutate(p.id)} className="shrink-0 text-text-faint hover:text-text">✕</button>
            </div>
          ))}
          {isAdmin && <input aria-label="Search coaches" value={q} onChange={(e) => runSearch(e.target.value)} placeholder="Invite a co-coach by name or email…"
            className="mt-2 w-full rounded-[10px] border border-line bg-surface2 px-3 py-2 text-sm text-text" />}
          {results.filter((r) => !members.some((m) => m.coach_id === r.id) && !invited.some((p) => p.coach_id === r.id)).map((r) => (
            <button key={r.id} aria-label={`Invite ${r.name}`} onClick={() => { request.mutate(r.id); setQ(''); setResults([]) }}
              className="flex w-full items-center gap-2 py-1 text-left text-sm hover:text-accent">
              <Avatar initials={r.initials} url={r.avatar_url} /> <span className="flex-1">{r.name}<span className="block text-xs text-text-mute">{r.title}</span></span> +
            </button>
          ))}
        </div>
      )}
    </div>
  )
}
