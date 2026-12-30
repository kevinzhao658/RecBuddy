import { LIMITS } from '../../lib/limits'
import { useEffect, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Modal } from '../../components/ui/Modal'
import { Button } from '../../components/ui/Button'
import { Avatar } from '../../components/ui/Avatar'
import { supabase } from '../../lib/supabase'
import { useMe, useUpdateProfile, useUploadAvatar, useDeleteAccount } from '../../lib/queries/me'
import { useRoster } from '../../lib/queries/roster'
import { EyeIcon, EyeOffIcon } from '../../components/ui/FormIcons'
import { useUnit } from '../../lib/useUnit'
import { CoachingFields } from '../../components/ui/CoachingFields'
import { coachProfileProblem, websiteUrl, type CoachProfile } from '../../lib/coachProfile'
import { BlockedList } from './BlockedList'
import { SignInMethods } from './SignInMethods'
import { PROVIDERS, PROVIDER_LABEL, RETURN_TO, hasProvider, signInWithProvider, useIdentities } from '../../lib/signInMethods'

const field = 'w-full rounded-[10px] border border-line bg-surface2 px-3 py-2 text-sm text-text placeholder:text-text-faint focus:border-text-mute focus:outline-none'
const label = 'mb-1 block text-[11px] font-semibold text-text-faint'
const eyebrow = 'mb-2 text-[11px] font-bold text-accent'

/** `focus`: where a Google or Apple round trip left off. 'delete' means the
 *  person just re-verified, so the delete step opens ready to confirm. */
export function SettingsModal({ open, onClose, focus, notice }: {
  open: boolean; onClose: () => void; focus?: 'sign-in' | 'delete'
  /** A message to show on open, such as why connecting a provider failed. */
  notice?: string | null
}) {
  const me = useMe()
  const identities = useIdentities()
  // Unknown until identities load: keep the password UI (most accounts have one).
  const noPassword = identities.data ? !hasProvider(identities.data, 'email') : false
  const linkedProviders = PROVIDERS.filter((p) => hasProvider(identities.data, p))
  const qc = useQueryClient()
  const updateProfile = useUpdateProfile()
  const uploadAvatar = useUploadAvatar()
  const deleteAccount = useDeleteAccount()
  const roster = useRoster()
  const { unit, setUnit } = useUnit()

  const [name, setName] = useState('')
  const [coach, setCoach] = useState<CoachProfile>({ specialties: [], organization: '', website: '', bio: '', listed: false })
  const [email, setEmail] = useState('')
  const [emailStage, setEmailStage] = useState<'idle' | 'code'>('idle')
  const [code, setCode] = useState('')
  const [cooldown, setCooldown] = useState(0)
  const [oldPassword, setOldPassword] = useState('')
  const [password, setPassword] = useState('')
  const [showPw, setShowPw] = useState(false)
  const [confirmDelete, setConfirmDelete] = useState(false)
  const [deletePw, setDeletePw] = useState('')
  const [busy, setBusy] = useState(false)
  const [msg, setMsg] = useState<{ ok: boolean; text: string } | null>(null)

  // Seed fields from the loaded profile each time the modal opens.
  useEffect(() => {
    if (open && me.data) {
      setName(me.data.name); setCoach({
        specialties: me.data.specialties ?? [], organization: me.data.organization ?? '', website: me.data.website ?? '',
        bio: me.data.bio ?? '', listed: me.data.listed_to_athletes ?? false,
      })
      setEmail(me.data.email); setEmailStage('idle'); setCode(''); setCooldown(0)
      setOldPassword(''); setPassword(''); setShowPw(false); setMsg(notice ? { ok: false, text: notice } : null)
      setConfirmDelete(focus === 'delete'); setDeletePw('')
    }
  }, [open, me.data, focus, notice])

  // Resend cooldown tick.
  useEffect(() => {
    if (cooldown <= 0) return
    const t = setTimeout(() => setCooldown((c) => c - 1), 1000)
    return () => clearTimeout(t)
  }, [cooldown])

  const flash = (ok: boolean, text: string) => setMsg({ ok, text })

  const saveProfile = () => {
    const website = websiteUrl(coach.website)
    if (website === undefined) return flash(false, coachProfileProblem(coach)!)
    updateProfile.mutate({
      name: name.trim(), specialties: coach.specialties, organization: coach.organization.trim() || null,
      website, bio: coach.bio.trim() || null, listed_to_athletes: coach.listed,
    }, {
      onSuccess: () => flash(true, 'Profile updated.'),
      onError: (e: any) => flash(false, e.message),
    })
  }

  // Profile photo: validate, upload to storage, persist its URL on the profile.
  const onPickPhoto = (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0]
    e.target.value = '' // let the same file be re-picked after an error
    if (!file) return
    if (!file.type.startsWith('image/')) return flash(false, 'Please choose an image file.')
    if (file.size > 5 * 1024 * 1024) return flash(false, 'Please choose an image under 5 MB.')
    uploadAvatar.mutate(file, {
      onSuccess: () => flash(true, 'Photo updated.'),
      onError: (err: any) => flash(false, err.message),
    })
  }
  const removePhoto = () =>
    updateProfile.mutate({ avatar_url: null }, {
      onSuccess: () => flash(true, 'Photo removed.'),
      onError: (err: any) => flash(false, err.message),
    })

  // Email change via OTP code (no link / no leaving the modal).
  const sendEmailCode = async () => {
    setBusy(true)
    const { error } = await supabase.auth.updateUser({ email: email.trim() })
    setBusy(false)
    if (error) return flash(false, error.message)
    setEmailStage('code'); setCooldown(60); flash(true, `Code sent to ${email.trim()}.`)
  }
  const verifyEmailCode = async () => {
    setBusy(true)
    const { error } = await supabase.auth.verifyOtp({ email: email.trim(), token: code.trim(), type: 'email_change' })
    if (!error && me.data) await supabase.from('profiles').update({ email: email.trim() }).eq('id', me.data.id)
    setBusy(false)
    if (error) return flash(false, error.message || 'That code is wrong or has expired.')
    setEmailStage('idle'); setCode(''); qc.invalidateQueries({ queryKey: ['me'] }); flash(true, 'Email updated.')
  }

  const changePassword = async () => {
    if (!oldPassword) return flash(false, 'Enter your current password.')
    if (password.length < 6) return flash(false, 'Your new password needs at least six characters.')
    setBusy(true)
    const { error: vErr } = await supabase.auth.signInWithPassword({ email: me.data?.email ?? '', password: oldPassword })
    if (vErr) { setBusy(false); return flash(false, 'Your current password isn’t right.') }
    const { error } = await supabase.auth.updateUser({ password })
    setBusy(false)
    if (error) flash(false, error.message)
    else { setOldPassword(''); setPassword(''); flash(true, 'Password updated.') }
  }

  const eye = (
    <button type="button" aria-label="Toggle password visibility" onClick={() => setShowPw((s) => !s)}
      className="absolute right-2 top-1/2 -translate-y-1/2 text-text-faint hover:text-text-mute">{showPw ? <EyeOffIcon /> : <EyeIcon />}</button>
  )

  return (
    <Modal open={open} onClose={onClose}>
      <h3 className="mb-4 font-display text-xl font-bold">Settings</h3>
      <div className="flex max-h-[70vh] flex-col gap-5 overflow-y-auto pr-1">
        {/* Photo */}
        <section>
          <p className={eyebrow}>Photo</p>
          <div className="flex items-center gap-4">
            <Avatar initials={me.data?.initials ?? '·'} url={me.data?.avatar_url} size="lg" />
            <div className="flex flex-wrap items-center gap-2">
              <label className="cursor-pointer rounded-[10px] border border-line bg-surface2 px-3 py-1.5 text-sm font-semibold text-text-mute transition hover:border-text-mute hover:text-text">
                {uploadAvatar.isPending ? 'Uploading…' : me.data?.avatar_url ? 'Change photo' : 'Upload photo'}
                <input type="file" accept="image/*" aria-label="Upload photo" className="hidden" onChange={onPickPhoto} disabled={uploadAvatar.isPending} />
              </label>
              {me.data?.avatar_url && (
                <button type="button" onClick={removePhoto} disabled={updateProfile.isPending}
                  className="text-sm font-semibold text-text-faint transition hover:text-missed">Remove</button>
              )}
            </div>
          </div>
          <p className="mt-2 text-xs text-text-faint">JPG, PNG, or GIF, up to 5 MB.</p>
        </section>

        {/* Profile */}
        <section>
          <p className={eyebrow}>Profile</p>
          <span className={label}>Name</span>
          <input aria-label="Name" maxLength={LIMITS.personName} value={name} onChange={(e) => setName(e.target.value)} className={field} />
          <div className="mt-3">
            <CoachingFields value={coach} onChange={setCoach} />
          </div>
          <Button variant="ghost" onClick={saveProfile} disabled={updateProfile.isPending || !name.trim()} className="mt-3">Save profile</Button>
        </section>

        {/* Units */}
        <section>
          <p className={eyebrow}>Units</p>
          <div className="inline-flex rounded-[10px] bg-surface2 p-1">
            {(['mi', 'km'] as const).map((u) => (
              <button key={u} onClick={() => setUnit(u)}
                className={`rounded-[8px] px-4 py-1.5 text-sm transition ${unit === u ? 'bg-surface font-semibold text-text shadow-sm' : 'font-medium text-text-faint hover:text-text'}`}>
                {u === 'mi' ? 'Miles' : 'Kilometers'}
              </button>
            ))}
          </div>
          <p className="mt-1 text-xs text-text-faint">This applies to your plans, the editor, and stats.</p>
        </section>

        {/* Email */}
        <section>
          <p className={eyebrow}>Email</p>
          {emailStage === 'idle' ? (
            <>
              <input aria-label="Email" type="email" value={email} onChange={(e) => setEmail(e.target.value)} className={field} />
              <Button variant="ghost" onClick={sendEmailCode} disabled={busy || !email.trim() || email.trim() === me.data?.email} className="mt-2">Send code</Button>
              <p className="mt-1 text-xs text-text-faint">We’ll email a six-digit code to the new address.</p>
            </>
          ) : (
            <>
              <p className="mb-2 text-xs text-text-faint">Enter the code sent to <span className="text-text">{email.trim()}</span>.</p>
              <input aria-label="Email code" inputMode="numeric" value={code}
                onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
                placeholder="Six-digit code" className={`${field} font-num tracking-[0.3em]`} />
              <div className="mt-2 flex items-center gap-3">
                <Button variant="ghost" onClick={verifyEmailCode} disabled={busy || code.length < 6}>Verify & update</Button>
                <button type="button" onClick={sendEmailCode} disabled={cooldown > 0 || busy}
                  className="text-xs font-semibold text-accent disabled:text-text-faint disabled:hover:brightness-100">
                  {cooldown > 0 ? `Resend in ${cooldown}s` : 'Resend code'}
                </button>
                <button type="button" onClick={() => { setEmailStage('idle'); setCode('') }} className="ml-auto text-xs text-text-faint hover:text-text">Cancel</button>
              </div>
            </>
          )}
        </section>

        <SignInMethods onMessage={flash} />

        {/* Password (accounts without one set it from Sign-in methods) */}
        {!noPassword && <section>
          <p className={eyebrow}>Password</p>
          <div className="relative mb-2">
            <input aria-label="Current password" type={showPw ? 'text' : 'password'} value={oldPassword} onChange={(e) => setOldPassword(e.target.value)} placeholder="Current password" className={`${field} pr-10`} />
            {eye}
          </div>
          <div className="relative">
            <input aria-label="New password" type={showPw ? 'text' : 'password'} value={password} onChange={(e) => setPassword(e.target.value)} placeholder="New password (six characters or more)" className={`${field} pr-10`} />
            {eye}
          </div>
          <Button variant="ghost" onClick={changePassword} disabled={busy || !oldPassword || !password} className="mt-2">Change password</Button>
        </section>}

        {/* Blocked people */}
        <section>
          <p className={eyebrow}>Blocked</p>
          <BlockedList />
        </section>

        {/* Danger zone */}
        <section>
          <p className={`${eyebrow} !text-missed`}>Danger zone</p>
          {!confirmDelete ? (
            <button type="button" onClick={() => setConfirmDelete(true)}
              className="rounded-[10px] border border-missed/40 px-3 py-1.5 text-sm font-semibold text-missed transition hover:border-missed/60 hover:bg-missed/10">
              Delete account…
            </button>
          ) : (
            <div className="rounded-[12px] border border-missed/40 p-3">
              <p className="text-sm text-text">
                We’ll permanently delete your account, including your profile, workout library, invites, and chats.
                {(roster.data?.length ?? 0) > 0 && (
                  <> We’ll unlink your <span className="font-semibold">{roster.data!.length} athlete{roster.data!.length === 1 ? '' : 's'}</span>, and they’ll keep their plans and workouts.</>
                )}
                <span className="block mt-1 text-xs text-text-faint">
                  You can’t undo this. {noPassword
                    ? focus === 'delete'
                      ? <>Deleting <span className="text-text">{me.data?.email}</span>.</>
                      : 'Confirm it’s you by signing in again.'
                    : 'Enter your password to confirm.'}
                </span>
              </p>
              {noPassword && focus !== 'delete' ? (
                <div className="mt-2 flex flex-wrap gap-2">
                  {linkedProviders.map((p) => (
                    <button key={p} type="button"
                      onClick={() => signInWithProvider(p, RETURN_TO.delete).catch((e) => flash(false, e.message))}
                      className="rounded-[10px] border border-line px-3 py-1.5 text-sm font-semibold text-text hover:border-text-mute">
                      Confirm with {PROVIDER_LABEL[p]}
                    </button>
                  ))}
                </div>
              ) : !noPassword && (
                <input aria-label="Confirm password" type="password" value={deletePw} onChange={(e) => setDeletePw(e.target.value)}
                  placeholder="Current password" className={`${field} mt-2`} />
              )}
              <div className="mt-2 flex items-center gap-3">
                {(!noPassword || focus === 'delete') && <button type="button" disabled={(!noPassword && !deletePw) || deleteAccount.isPending}
                  onClick={() => deleteAccount.mutate(noPassword ? undefined : deletePw, { onError: (e: any) => flash(false, e.message) })}
                  className="rounded-[10px] bg-missed px-3 py-1.5 text-sm font-semibold text-white transition hover:brightness-110 disabled:opacity-50">
                  {deleteAccount.isPending ? 'Deleting…' : 'Permanently delete'}
                </button>}
                <button type="button" onClick={() => { setConfirmDelete(false); setDeletePw('') }} className="text-xs text-text-faint hover:text-text">Cancel</button>
              </div>
            </div>
          )}
        </section>

        {msg && <p className={`text-sm ${msg.ok ? 'text-accent' : 'text-missed'}`}>{msg.text}</p>}
      </div>
      <Button onClick={onClose} className="mt-4 w-full">Done</Button>
    </Modal>
  )
}
