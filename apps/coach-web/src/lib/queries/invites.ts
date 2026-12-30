import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import type { SupabaseClient } from '@supabase/supabase-js'
import { supabase } from '../supabase'
import type { Invite } from '../types'

/** Codes nobody has used that still work, soonest to expire first. */
export async function fetchPendingInvites(client: SupabaseClient): Promise<Invite[]> {
  const { data, error } = await client.from('invites').select('*').is('consumed_at', null)
    .gt('expires_at', new Date().toISOString()).order('expires_at')
  if (error) throw error
  return data as Invite[]
}
/** 'Expires in 12 days', by the coach's own calendar days. */
export function inviteExpiry(expiresAt: string, now = new Date()): string {
  const end = new Date(expiresAt)
  if (end <= now) return 'Expired'
  const day = (d: Date) => Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 86_400_000
  const days = day(end) - day(now)
  return days === 0 ? 'Expires today' : days === 1 ? 'Expires tomorrow' : `Expires in ${days} days`
}
export function usePendingInvites() {
  return useQuery({ queryKey: ['invites'], queryFn: () => fetchPendingInvites(supabase) })
}
export interface InviteDraft {
  athleteName: string; goalRace?: string | null; goalDistance?: string | null
  goalDate?: string | null; goalTime?: string | null; startDate?: string | null
}
export function useCreateInvite() {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: async (draft: InviteDraft) => {
      const { data, error } = await supabase.rpc('create_invite', {
        p_athlete_name: draft.athleteName,
        p_goal_race: draft.goalRace || null,
        p_goal_distance: draft.goalDistance || null,
        p_goal_date: draft.goalDate || null,
        p_goal_time: draft.goalTime || null,
        p_start_date: draft.startDate || null,
      })
      if (error) throw error
      return data as string
    },
    onSuccess: () => qc.invalidateQueries({ queryKey: ['invites'] }),
  })
}
export function useRevokeInvite() {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: async (id: string) => { const { error } = await supabase.from('invites').delete().eq('id', id); if (error) throw error },
    onSuccess: () => qc.invalidateQueries({ queryKey: ['invites'] }),
  })
}
