import { useState } from 'react'
import { supabase } from '../../lib/supabase'
import { useMe } from '../../lib/queries/me'
import { AppleIcon, GoogleIcon, MailIcon } from '../../components/ui/FormIcons'
import {
  PROVIDERS, PROVIDER_LABEL, connectProvider, hasProvider, useDisconnectProvider, useEnabledProviders, useIdentities, type Provider,
} from '../../lib/signInMethods'

const eyebrow = 'mb-2 text-[11px] font-bold uppercase tracking-[0.14em] text-accent'
const ICON: Record<Provider, React.ReactNode> = { google: <GoogleIcon />, apple: <AppleIcon /> }
const action = 'text-xs font-semibold text-accent hover:brightness-110 disabled:text-text-faint'

/** Every way into this account. Google and Apple connect to it here, so
 *  either one opens the same profile as the email and password. */
export function SignInMethods({ onMessage }: { onMessage: (ok: boolean, text: string) => void }) {
  const me = useMe()
  const identities = useIdentities()
  const enabled = useEnabledProviders()
  const disconnect = useDisconnectProvider()
  const [pending, setPending] = useState<string | null>(null)
  const ids = identities.data
  // Supabase refuses to remove the last way in; don't offer it.
  const canRemove = (ids?.length ?? 0) > 1

  const connect = async (p: Provider) => {
    setPending(p)
    try { await connectProvider(p) } catch (e) { setPending(null); onMessage(false, e instanceof Error ? e.message : String(e)) }
  }
  const remove = (p: Provider) => {
    const identity = ids?.find((i) => i.provider === p)
    if (!identity) return
    disconnect.mutate(identity, {
      onSuccess: () => onMessage(true, `${PROVIDER_LABEL[p]} disconnected.`),
      onError: (e: Error) => onMessage(false, e.message),
    })
  }
  const setPassword = async () => {
    const email = me.data?.email
    if (!email) return
    setPending('email')
    const { error } = await supabase.auth.resetPasswordForEmail(email, { redirectTo: `${window.location.origin}/reset-password` })
    setPending(null)
    onMessage(!error, error ? error.message : `We emailed ${email} a link to set your password.`)
  }

  return (
    <section>
      <p className={eyebrow}>Sign-in methods</p>
      <ul className="divide-y divide-line rounded-[12px] border border-line" aria-label="Sign-in methods">
        <li className="flex items-center gap-3 px-3 py-2.5">
          <MailIcon />
          <span className="flex-1 text-sm">Email and password</span>
          {!ids ? null : hasProvider(ids, 'email')
            ? <span className="text-xs text-text-faint">On</span>
            : <button type="button" className={action} onClick={setPassword} disabled={pending !== null}>
                {pending === 'email' ? 'Sending…' : 'Set a password'}
              </button>}
        </li>
        {PROVIDERS.map((p) => {
          const linked = hasProvider(ids, p)
          // A provider the backend has off can't be connected; a linked one
          // stays listed so it can still be disconnected.
          if (!linked && !enabled?.includes(p)) return null
          return (
            <li key={p} className="flex items-center gap-3 px-3 py-2.5">
              {ICON[p]}
              <span className="flex-1 text-sm">
                {PROVIDER_LABEL[p]}
                {linked && <span className="ml-2 text-xs text-text-faint">Connected</span>}
              </span>
              {!ids ? null : linked
                ? canRemove && (
                    <button type="button" className={`${action} !text-text-mute hover:!text-missed`} onClick={() => remove(p)} disabled={disconnect.isPending}
                      aria-label={`Disconnect ${PROVIDER_LABEL[p]}`}>Disconnect</button>
                  )
                : <button type="button" className={action} onClick={() => connect(p)} disabled={pending !== null}
                    aria-label={`Connect ${PROVIDER_LABEL[p]}`}>
                    {pending === p ? 'Opening…' : 'Connect'}
                  </button>}
            </li>
          )
        })}
      </ul>
      <p className="mt-1 text-xs text-text-faint">You can use any of these to sign in to this account.</p>
    </section>
  )
}
