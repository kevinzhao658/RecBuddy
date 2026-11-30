import { useEffect, useState } from 'react'
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import type { UserIdentity } from '@supabase/supabase-js'
import { supabase } from './supabase'

/** Google and Apple sign-in. Both run Supabase's OAuth redirect flow and come
 *  back to the page that started it. Signing in with a provider whose verified
 *  email matches an existing account opens that account. */
export type Provider = 'google' | 'apple'
export const PROVIDERS: Provider[] = ['google', 'apple']
export const PROVIDER_LABEL: Record<Provider, string> = { google: 'Google', apple: 'Apple' }

/** Where to send someone back to; the query string tells the page why. */
export const RETURN_TO = {
  /** Settings reopens on the sign-in methods after connecting a provider. */
  settings: '/coach?settings=sign-in',
  /** Settings reopens on the delete step after re-verifying. */
  delete: '/coach?settings=delete',
}

/** The providers the backend has turned on. A button for one that's off would
 *  land on Supabase's raw "provider is not enabled" page, so callers show only
 *  these. Null while loading; empty when the backend can't be reached. */
export function useEnabledProviders(): Provider[] | null {
  const [enabled, setEnabled] = useState<Provider[] | null>(null)
  useEffect(() => {
    let live = true
    fetch(`${import.meta.env.VITE_SUPABASE_URL}/auth/v1/settings`, { headers: { apikey: import.meta.env.VITE_SUPABASE_ANON_KEY } })
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error(`auth settings ${r.status}`))))
      .then((s: { external?: Record<string, boolean> }) => PROVIDERS.filter((p) => s.external?.[p]))
      .catch(() => [])
      .then((list) => { if (live) setEnabled(list) })
    return () => { live = false }
  }, [])
  return enabled
}

function absolute(path: string) {
  return `${window.location.origin}${path}`
}

export async function signInWithProvider(provider: Provider, returnPath: string) {
  const { error } = await supabase.auth.signInWithOAuth({ provider, options: { redirectTo: absolute(returnPath) } })
  if (error) throw error
}

/** The signed-in account's identities: `email` (has a password), `google`, `apple`. */
export function useIdentities() {
  return useQuery({
    queryKey: ['identities'],
    queryFn: async (): Promise<UserIdentity[]> => {
      const { data, error } = await supabase.auth.getUserIdentities()
      if (error) throw error
      return data.identities
    },
  })
}

export function hasProvider(identities: UserIdentity[] | undefined, provider: string) {
  return !!identities?.some((i) => i.provider === provider)
}

/** Connect a provider to the signed-in account (leaves the page and comes back). */
export async function connectProvider(provider: Provider) {
  const { error } = await supabase.auth.linkIdentity({ provider, options: { redirectTo: absolute(RETURN_TO.settings) } })
  if (error) throw error
}

export function useDisconnectProvider() {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: async (identity: UserIdentity) => {
      const { error } = await supabase.auth.unlinkIdentity(identity)
      if (error) throw error
    },
    onSuccess: () => qc.invalidateQueries({ queryKey: ['identities'] }),
  })
}
