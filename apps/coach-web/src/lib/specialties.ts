/** What a coach coaches. Matches `valid_specialties` in the database. */
export const SPECIALTIES = [
  { value: 'running', label: 'Running' }, { value: 'biking', label: 'Biking' }, { value: 'swimming', label: 'Swimming' },
  { value: 'strength', label: 'Strength' }, { value: 'physio', label: 'Physio' }, { value: 'other', label: 'Other' },
] as const
export type Specialty = (typeof SPECIALTIES)[number]['value']

/** "Running, Strength", in the order above. */
export function specialtyText(picked: Specialty[] | null | undefined): string {
  return SPECIALTIES.filter((s) => picked?.includes(s.value)).map((s) => s.label).join(', ')
}
