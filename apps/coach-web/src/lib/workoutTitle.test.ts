import { defaultTitle, titleAfterTypeChange } from './workoutTitle'

test('every type has a default title', () => {
  expect((['easy', 'long', 'speed', 'tempo', 'recovery', 'cross', 'rest', 'other'] as const).map(defaultTitle)).toEqual(
    ['Easy Run', 'Long Run', 'Intervals', 'Tempo Run', 'Recovery Run', 'Cross Training', 'Rest Day', 'Other'])
})

test("the title follows the type until it's typed over", () => {
  expect(titleAfterTypeChange('Easy Run', 'easy', 'tempo')).toBe('Tempo Run')
  expect(titleAfterTypeChange('Hill Repeats', 'speed', 'tempo')).toBe('Hill Repeats')
  expect(titleAfterTypeChange('  ', 'easy', 'long')).toBe('Long Run')
  // A default that belongs to another type was typed on purpose.
  expect(titleAfterTypeChange('Easy Run', 'long', 'tempo')).toBe('Easy Run')
})
