import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import SignupPage from './SignupPage'

test('renders signup with coaching title chips', () => {
  render(<MemoryRouter><SignupPage /></MemoryRouter>)
  expect(screen.getByLabelText(/full name/i)).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /head coach/i })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /create account/i })).toBeInTheDocument()
})

test('legal sentence links to terms and privacy', () => {
  render(<MemoryRouter><SignupPage /></MemoryRouter>)
  expect(screen.getByRole('link', { name: 'Terms & Conditions' })).toHaveAttribute('href', '/terms')
  expect(screen.getByRole('link', { name: 'Privacy Policy' })).toHaveAttribute('href', '/privacy')
})

test('offers Google and Apple signup', () => {
  render(<MemoryRouter><SignupPage /></MemoryRouter>)
  expect(screen.getByRole('button', { name: /sign up with google/i })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /sign up with apple/i })).toBeInTheDocument()
})

test('after Google or Apple, asks only for the coaching title', async () => {
  const authMod = await import('../auth/AuthProvider')
  vi.spyOn(authMod, 'useAuth').mockReturnValue({ session: { user: { email: 'coach@gmail.com' }, access_token: 't' }, loading: false } as any)
  render(<MemoryRouter><SignupPage /></MemoryRouter>)
  expect(screen.getByText(/finish your coach account/i)).toBeInTheDocument()
  expect(screen.getByText('coach@gmail.com')).toBeInTheDocument()
  expect(screen.queryByLabelText(/password/i)).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: /strength coach/i })).toBeInTheDocument()
})
