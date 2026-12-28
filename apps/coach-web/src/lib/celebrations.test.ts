import { stackBadges, firstEmoji, coachNames, type Celebration } from './celebrations'

const c = (emoji: string, coach: string): Celebration => ({ emoji, coach_id: coach, coach_name: coach, created_at: '' })

test('matching emojis stack with a count, most sent first, ties by earliest', () => {
  expect(stackBadges([c('👏', 'Dani'), c('🎉', 'Dani'), c('🎉', 'Marcus'), c('🚀', 'Marcus')]))
    .toEqual([{ emoji: '🎉', count: 2 }, { emoji: '👏', count: 1 }, { emoji: '🚀', count: 1 }])
})

test('names each coach once, in the order they first sent one', () => {
  expect(coachNames([c('🎉', 'Dani'), c('👏', 'Dani'), c('🎉', 'Marcus')])).toBe('Dani and Marcus')
  expect(coachNames([c('🎉', 'Dani'), c('🎉', 'Marcus'), c('🎉', 'Lena')])).toBe('Dani, Marcus, and Lena')
})

test('finds the first emoji in typed text, whole, and ignores words and numbers', () => {
  expect(firstEmoji('nice 👩🏽‍🚀!')).toBe('👩🏽‍🚀')
  expect(firstEmoji('🇺🇸')).toBe('🇺🇸')
  expect(firstEmoji('good job 10')).toBeNull()
  expect(firstEmoji('©')).toBeNull()
  expect(firstEmoji('')).toBeNull()
})
