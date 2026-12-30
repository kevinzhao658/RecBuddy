import { render, screen, fireEvent } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import SignupPage from './SignupPage'
import { stubAuthSettings } from '../test/authSettings'

afterEach(() => vi.restoreAllMocks())

test('asks what you coach, and needs at least one answer', () => {
  render(<MemoryRouter><SignupPage /></MemoryRouter>)
  expect(screen.getByLabelText(/full name/i)).toBeInTheDocument()
  const running = screen.getByRole('button', { name: 'Running' })
  expect(running).toHaveAttribute('aria-pressed', 'false')
  fireEvent.click(running); fireEvent.click(screen.getByRole('button', { name: 'Strength' }))
  expect(running).toHaveAttribute('aria-pressed', 'true')
  expect(screen.getByRole('button', { name: 'Strength' })).toHaveAttribute('aria-pressed', 'true')
  expect(screen.getByRole('checkbox', { name: /let athletes find me/i })).toBeChecked()
  expect(screen.getByRole('button', { name: /create account/i })).toBeInTheDocument()
})

test('legal sentence links to terms and privacy', () => {
  render(<MemoryRouter><SignupPage /></MemoryRouter>)
  expect(screen.getByRole('link', { name: 'Terms & Conditions' })).toHaveAttribute('href', '/terms')
  expect(screen.getByRole('link', { name: 'Privacy Policy' })).toHaveAttribute('href', '/privacy')
})

test('offers Google and Apple signup', async () => {
  stubAuthSettings()
  render(<MemoryRouter><SignupPage /></MemoryRouter>)
  expect(await screen.findByRole('button', { name: /sign up with google/i })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /sign up with apple/i })).toBeInTheDocument()
  expect(screen.getByText('or with email')).toBeInTheDocument()
})

test('after Google or Apple, asks only what you coach', async () => {
  const authMod = await import('../auth/AuthProvider')
  vi.spyOn(authMod, 'useAuth').mockReturnValue({ session: { user: { email: 'coach@gmail.com' }, access_token: 't' }, loading: false } as any)
  render(<MemoryRouter><SignupPage /></MemoryRouter>)
  expect(screen.getByText(/finish your coach account/i)).toBeInTheDocument()
  expect(screen.getByText('coach@gmail.com')).toBeInTheDocument()
  expect(screen.queryByLabelText(/password/i)).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Strength' })).toBeInTheDocument()
})
