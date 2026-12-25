import { creatorLabel } from './workoutCreator'

test('says who planned or added a workout', () => {
  expect(creatorLabel({ created_by_coach: true, created_by_name: 'Dani Brooks' })).toBe('Planned by Dani Brooks')
  expect(creatorLabel({ created_by_coach: false, created_by_name: 'Maya' })).toBe('Added by Maya')
})

test('says nothing for older workouts or a deleted coach', () => {
  expect(creatorLabel({ created_by_coach: null, created_by_name: null })).toBeNull()
  expect(creatorLabel({ created_by_coach: true, created_by_name: null })).toBeNull()
})
