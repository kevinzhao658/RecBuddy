import { useState } from 'react'
import { AppleIcon, GoogleIcon } from './FormIcons'
import { PROVIDER_LABEL, signInWithProvider, useEnabledProviders, type Provider } from '../../lib/signInMethods'

const ICON: Record<Provider, React.ReactNode> = { google: <GoogleIcon />, apple: <AppleIcon /> }

/** "Continue with Google" and "Continue with Apple". Each leaves for the
 *  provider and comes back to `returnPath`, signed in. Shows only providers the
 *  backend has on, with the divider (`dividerAbove` or `dividerBelow`) that
 *  separates them from the email form; nothing at all when none are on. */
export function ProviderButtons({ returnPath, verb = 'Continue with', dividerAbove, dividerBelow, onError }: {
  returnPath: string
  verb?: string
  dividerAbove?: string
  dividerBelow?: string
  onError: (message: string) => void
}) {
  const enabled = useEnabledProviders()
  const [pending, setPending] = useState<Provider | null>(null)
  if (!enabled?.length) return null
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
    <>
      {dividerAbove && <Divider label={dividerAbove} />}
      <div className="flex flex-col gap-2.5">
        {(['apple', 'google'] as Provider[]).filter((p) => enabled.includes(p)).map((p) => (
          <button key={p} type="button" onClick={() => go(p)} disabled={pending !== null}
            className="flex w-full items-center justify-center gap-2 rounded-[12px] border border-line bg-surface2 py-2.5 text-sm font-semibold text-text hover:border-text-mute disabled:opacity-60">
            {ICON[p]} {pending === p ? `Opening ${PROVIDER_LABEL[p]}…` : `${verb} ${PROVIDER_LABEL[p]}`}
          </button>
        ))}
      </div>
      {dividerBelow && <Divider label={dividerBelow} />}
    </>
  )
}

function Divider({ label }: { label: string }) {
  return (
    <div className="my-1 flex items-center gap-3 text-xs text-text-faint">
      <span className="h-px flex-1 bg-line" />{label}<span className="h-px flex-1 bg-line" />
    </div>
  )
}
