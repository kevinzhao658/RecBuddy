import { useState } from 'react'
import { AppleIcon, GoogleIcon } from './FormIcons'
import { PROVIDER_LABEL, signInWithProvider, type Provider } from '../../lib/signInMethods'

const ICON: Record<Provider, React.ReactNode> = { google: <GoogleIcon />, apple: <AppleIcon /> }

/** "Continue with Google" and "Continue with Apple". Each leaves for the
 *  provider and comes back to `returnPath`, signed in. */
export function ProviderButtons({ returnPath, verb = 'Continue with', onError }: {
  returnPath: string
  verb?: string
  onError: (message: string) => void
}) {
  const [pending, setPending] = useState<Provider | null>(null)
  const go = async (p: Provider) => {
    setPending(p)
    try {
      await signInWithProvider(p, returnPath)
    } catch (e) {
      setPending(null)
      onError(e instanceof Error ? e.message : `${PROVIDER_LABEL[p]} sign-in failed.`)
    }
  }
  return (
    <div className="flex flex-col gap-2.5">
      {(['apple', 'google'] as Provider[]).map((p) => (
        <button key={p} type="button" onClick={() => go(p)} disabled={pending !== null}
          className="flex w-full items-center justify-center gap-2 rounded-[12px] border border-line bg-surface2 py-2.5 text-sm font-semibold text-text hover:border-text-mute disabled:opacity-60">
          {ICON[p]} {pending === p ? `Opening ${PROVIDER_LABEL[p]}…` : `${verb} ${PROVIDER_LABEL[p]}`}
        </button>
      ))}
    </div>
  )
}
