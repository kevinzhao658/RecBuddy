import { useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import { SettingsModal } from './SettingsModal'
import { parseAuthError } from '../../lib/authRedirect'

/** Reopens Settings after a Google or Apple round trip (connecting a provider,
 *  or re-verifying before deleting the account). The return URL carries
 *  `?settings=sign-in|delete`; a failure comes back in the hash. Rendered beside
 *  the page, not in the sidebar, so it shows on phones too. */
export function SettingsFromLink() {
  const [params, setParams] = useSearchParams()
  const focus = params.get('settings')
  const [notice] = useState(() => parseAuthError(window.location.hash)?.description || null)
  if (focus !== 'sign-in' && focus !== 'delete') return null
  const close = () => {
    const next = new URLSearchParams(params)
    next.delete('settings')
    setParams(next, { replace: true })
  }
  // A failed round trip didn't re-verify anyone, so don't open the delete step armed.
  return <SettingsModal open onClose={close} focus={notice ? 'sign-in' : focus} notice={notice} />
}
