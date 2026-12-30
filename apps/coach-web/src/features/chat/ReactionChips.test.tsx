import { render, screen } from '@testing-library/react'
import { ReactionChips } from './ReactionChips'

const items = [
  { kind: 'like', emoji: '👍', label: 'Like', count: 2, mine: false, names: ['Maya Chen', 'Marcus Hale'] },
  { kind: 'congrats', emoji: '🎉', label: 'Congratulate', count: 1, mine: true, names: ['You'] },
] as any

test('used reactions show as labels with counts and who reacted, never as buttons', () => {
  render(<ReactionChips items={items} />)
  expect(screen.getByLabelText('Like, 2: Maya Chen, Marcus Hale')).toHaveAttribute('title', 'Maya Chen, Marcus Hale')
  expect(screen.getByLabelText('Congratulate, 1: You')).toHaveClass('border-accent')
  expect(screen.queryAllByRole('button')).toHaveLength(0)
})

test('nothing renders when there are no reactions', () => {
  const { container } = render(<ReactionChips items={[]} />)
  expect(container).toBeEmptyDOMElement()
})
