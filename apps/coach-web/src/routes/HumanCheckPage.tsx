import { useEffect } from 'react'
import { Turnstile } from '../components/ui/Turnstile'

type Bridge = { webkit?: { messageHandlers?: { humanCheck?: { postMessage: (token: string) => void } } } }

/** The human check on its own, for the iPhone app to show inside coach sign-up.
 *  The token goes to the app, which sends it along with the rest of the answers. */
export default function HumanCheckPage() {
  // The app's own background shows through.
  useEffect(() => {
    for (const el of [document.documentElement, document.body]) el.style.background = 'transparent'
  }, [])
  return (
    <div className="flex min-h-screen items-start justify-center">
      <Turnstile onToken={(token) => (window as Bridge).webkit?.messageHandlers?.humanCheck?.postMessage(token)} />
    </div>
  )
}
