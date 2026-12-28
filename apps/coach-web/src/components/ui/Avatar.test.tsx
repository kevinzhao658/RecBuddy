import { render, screen } from '@testing-library/react'
import { Avatar } from './Avatar'

test('shows initials on glass without a photo', () => {
  render(<Avatar initials="DB" />)
  expect(screen.getByText('DB')).toHaveClass('rb-avatar')
})

test('shows the photo when there is one', () => {
  render(<Avatar initials="DB" url="https://example.test/dani.jpg" />)
  expect(screen.getByRole('img', { name: 'DB' })).toHaveAttribute('src', 'https://example.test/dani.jpg')
  expect(screen.queryByText('DB')).not.toBeInTheDocument()
})
