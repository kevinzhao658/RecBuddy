import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import TermsPage from './TermsPage'

test('renders all seventeen sections with the support contact', () => {
  render(<MemoryRouter><TermsPage /></MemoryRouter>)
  expect(screen.getByRole('heading', { level: 1, name: 'Terms & Conditions' })).toBeInTheDocument()
  expect(screen.getByRole('heading', { level: 2, name: '1. Acceptance of Terms' })).toBeInTheDocument()
  expect(screen.getByRole('heading', { level: 2, name: '2. Eligibility' })).toBeInTheDocument()
  expect(screen.getByRole('heading', { level: 2, name: '4. Role of RecBuddy; Coaches' })).toBeInTheDocument()
  expect(screen.getByRole('heading', { level: 2, name: '12. Disclaimer of Warranties' })).toBeInTheDocument()
  expect(screen.getByRole('heading', { level: 2, name: '14. Governing Law & Venue' })).toBeInTheDocument()
  expect(screen.getByRole('heading', { level: 2, name: '17. Contact' })).toBeInTheDocument()
  expect(screen.getAllByRole('heading', { level: 2 })).toHaveLength(17)
  expect(screen.getByText(/at least 13 years old/)).toBeInTheDocument()
  expect(screen.getByText(/State of New York/)).toBeInTheDocument()
  expect(screen.getByText(/zero tolerance for objectionable content/)).toBeInTheDocument()
  expect(screen.getAllByText(/support@recbuddy\.app/).length).toBeGreaterThanOrEqual(2)
  expect(screen.queryByText(/kevin@recbuddy\.app/)).not.toBeInTheDocument()
  expect(screen.getByText(/last updated december 26, 2026/i)).toBeInTheDocument()
  expect(screen.queryByText(/stops them from messaging you or seeing your chat/)).not.toBeInTheDocument()
  expect(screen.getByText(/in a group chat you both belong to, you stop seeing their messages/)).toBeInTheDocument()
  expect(screen.getByText(/messages, reactions, and celebration emojis you send in conversations, including group chats/)).toBeInTheDocument()
})

test('Your Content covers videos', () => {
  render(<MemoryRouter><TermsPage /></MemoryRouter>)
  expect(screen.getByText(/messages, notes, photos, videos, workouts you add, logged workouts/)).toBeInTheDocument()
})

test('covers workouts athletes add or change', () => {
  render(<MemoryRouter><TermsPage /></MemoryRouter>)
  expect(screen.getByText(/Athletes can also add workouts to their own plan/)).toBeInTheDocument()
  expect(screen.getByText(/does not review or approve workouts that athletes add or change/)).toBeInTheDocument()
  expect(screen.getByText(/Workouts you add yourself are yours/)).toBeInTheDocument()
  expect(screen.getByText(/Settings → Account → Delete account/)).toBeInTheDocument()
})

test('the iPhone app and the manuscript have the same Terms', () => {
  const root = resolve(process.cwd(), '../..')
  const ios = readFileSync(resolve(root, 'apps/athlete-ios/RecBuddy/Views/Account/TermsView.swift'), 'utf8')
  const manuscript = readFileSync(resolve(root, 'docs/appstore/terms.md'), 'utf8')
  const { container } = render(<MemoryRouter><TermsPage /></MemoryRouter>)
  const paragraphs = [...container.querySelectorAll('section p')].map((p) => p.textContent!)
  expect(paragraphs).toHaveLength(17)
  for (const text of paragraphs) {
    expect(ios).toContain(text)
    expect(manuscript).toContain(text)
  }
})
