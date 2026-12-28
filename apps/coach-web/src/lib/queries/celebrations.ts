import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query'
import type { SupabaseClient } from '@supabase/supabase-js'
import { supabase } from '../supabase'
import type { Celebration } from '../celebrations'

export async function fetchCelebrations(client: SupabaseClient, workoutId: string): Promise<Celebration[]> {
  const { data, error } = await client.rpc('workout_celebrations_for', { p_workout_id: workoutId })
  if (error) throw error
  return data as Celebration[]
}
export async function celebrate(client: SupabaseClient, workoutId: string, emoji: string): Promise<void> {
  const { error } = await client.rpc('celebrate_workout', { p_workout_id: workoutId, p_emoji: emoji })
  if (error) throw error
}

export interface CoachSettings { celebration_emojis: string[] }
/** Set in the iPhone app. A coach who never changed them has no row yet. */
export async function fetchCoachSettings(client: SupabaseClient, coachId: string): Promise<CoachSettings> {
  const { data, error } = await client.from('coach_settings').select('celebration_emojis').eq('coach_id', coachId).maybeSingle()
  if (error) throw error
  return data ?? { celebration_emojis: ['🎉'] }
}

export function useCelebrations(workoutId: string) {
  return useQuery({ queryKey: ['celebrations', workoutId], queryFn: () => fetchCelebrations(supabase, workoutId) })
}
export function useCelebrate(workoutId: string) {
  const qc = useQueryClient()
  return useMutation({
    mutationFn: (emoji: string) => celebrate(supabase, workoutId, emoji),
    // Waits for the new list, so a sent emoji never looks unsent in between.
    onSuccess: () => qc.invalidateQueries({ queryKey: ['celebrations', workoutId] }),
  })
}
export function useCoachSettings(coachId: string | undefined) {
  return useQuery({ queryKey: ['coach-settings', coachId], queryFn: () => fetchCoachSettings(supabase, coachId!), enabled: !!coachId })
}
