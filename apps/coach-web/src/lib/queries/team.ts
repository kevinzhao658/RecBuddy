import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import type { SupabaseClient } from '@supabase/supabase-js'
import { supabase } from '../supabase'
import type { CoachTitle } from '../types'

import type { CoachPermission } from '../types'

export interface CoachHit { id: string; name: string; title: CoachTitle; initials: string; avatar_url: string | null }
export interface TeamMember { coach_id: string; relationship: 'head' | 'assistant'; permission: CoachPermission; coach: { name: string; title: CoachTitle; initials: string; avatar_url: string | null } }

export async function searchCoaches(client: SupabaseClient, query: string): Promise<CoachHit[]> {
  const { data, error } = await client.rpc('search_coaches', { p_query: query }); if (error) throw error; return data as CoachHit[]
}
export async function fetchTeam(client: SupabaseClient, athleteId: string): Promise<TeamMember[]> {
  // Use the get_team RPC, not a plain embed: profiles RLS hides other coaches'
  // profiles from a coach, so an embed returns a null `coach` for co-coaches.
  const { data, error } = await client.rpc('get_team', { p_athlete_id: athleteId })
  if (error) throw error
  return (data as any[]).map((r) => ({
    coach_id: r.coach_id,
    relationship: r.relationship,
    permission: r.permission,
    coach: { name: r.name, title: r.title, initials: r.initials, avatar_url: r.avatar_url ?? null },
  }))
}
export function useSetCoachPermission(athleteId: string) {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: async ({ coachId, permission }: { coachId: string; permission: CoachPermission }) => {
      const { error } = await supabase.rpc('set_coach_permission', { p_coach_id: coachId, p_athlete_id: athleteId, p_permission: permission })
      if (error) throw error
    },
    onSuccess: () => { qc.invalidateQueries({ queryKey: ['team', athleteId] }); qc.invalidateQueries({ queryKey: ['roster'] }) },
  })
}
/** Name a new head coach. The old one stays on as an assistant with Admin access. */
export function useSetCoachRole(athleteId: string) {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: async ({ coachId, role }: { coachId: string; role: 'head' | 'assistant' }) => {
      const { error } = await supabase.rpc('set_coach_role', { p_coach_id: coachId, p_athlete_id: athleteId, p_role: role })
      if (error) throw error
    },
    onSuccess: () => { qc.invalidateQueries({ queryKey: ['team', athleteId] }); qc.invalidateQueries({ queryKey: ['roster'] }) },
  })
}
/** Ask a coach to join this athlete's team. They join only once they accept. */
export async function requestCoCoach(client: SupabaseClient, { coachId, athleteId }: { coachId: string; athleteId: string }) {
  const { error } = await client.rpc('request_co_coach', { p_athlete_id: athleteId, p_coach_id: coachId }); if (error) throw error
}
export interface PendingCoCoach { id: string; coach_id: string; name: string; initials: string; avatar_url: string | null; title: CoachTitle }
export async function fetchPendingCoCoaches(client: SupabaseClient, athleteId: string): Promise<PendingCoCoach[]> {
  const { data, error } = await client.rpc('pending_co_coaches', { p_athlete_id: athleteId }); if (error) throw error; return data as PendingCoCoach[]
}
export async function removeAssistant(client: SupabaseClient, { coachId, athleteId }: { coachId: string; athleteId: string }) {
  const { data, error } = await client.from('coach_athlete').delete().eq('coach_id', coachId).eq('athlete_id', athleteId).eq('relationship', 'assistant').select('coach_id')
  if (error) throw error
  if (!data?.length) throw new Error('Only the head coach can remove a coach.')
}
export function useTeam(athleteId: string) { return useQuery({ queryKey: ['team', athleteId], queryFn: () => fetchTeam(supabase, athleteId) }) }
export function useSearchCoaches() { return useMutation({ mutationFn: (q: string) => searchCoaches(supabase, q) }) }
export function usePendingCoCoaches(athleteId: string) { return useQuery({ queryKey: ['pending-co-coaches', athleteId], queryFn: () => fetchPendingCoCoaches(supabase, athleteId) }) }
export function useRequestCoCoach(athleteId: string) { const qc = useQueryClient(); return useMutation({ mutationFn: (coachId: string) => requestCoCoach(supabase, { coachId, athleteId }), onSuccess: () => qc.invalidateQueries({ queryKey: ['pending-co-coaches', athleteId] }) }) }
export function useCancelCoCoach(athleteId: string) {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: async (requestId: string) => { const { error } = await supabase.rpc('cancel_link_request', { p_id: requestId }); if (error) throw error },
    onSuccess: () => qc.invalidateQueries({ queryKey: ['pending-co-coaches', athleteId] }),
  })
}
export function useRemoveAssistant(athleteId: string) { const qc = useQueryClient(); return useMutation({ mutationFn: (coachId: string) => removeAssistant(supabase, { coachId, athleteId }), onSuccess: () => qc.invalidateQueries({ queryKey: ['team', athleteId] }) }) }
