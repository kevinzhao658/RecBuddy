import { render, screen } from '@testing-library/react'
import { TopBar } from './TopBar'

test('shows the athlete identity: name, goal race, and week', () => {
  render(<TopBar athlete={{ name: 'Jordan', initials: 'JR' } as any}
    monday="2026-07-06" plan={{ goal_race: 'Riverside Half', goal_date: '2026-08-23', start_date: '2026-06-08', plan_week: 1, plan_weeks: 12, status: 'On track' } as any} />)
  expect(screen.getByText('Jordan')).toBeInTheDocument()
  expect(screen.getByText(/Riverside Half/)).toBeInTheDocument()
  expect(screen.getByText(/Week 5 of 11/)).toBeInTheDocument()
})

test('leaves out what the plan does not have, instead of a made-up week', () => {
  const plan = { goal_race: null, goal_date: null, start_date: null, plan_week: 1, plan_weeks: 12, status: 'On track' }
  const { container, rerender } = render(<TopBar athlete={{ name: 'Jordan', initials: 'JR' } as any} monday="2026-07-06" plan={plan as any} />)
  expect(container.querySelector('p')).toBeNull()
  rerender(<TopBar athlete={{ name: 'Jordan', initials: 'JR' } as any} monday="2026-07-06" plan={{ ...plan, goal_race: 'Riverside Half' } as any} />)
  expect(container.querySelector('p')).toHaveTextContent(/^Riverside Half$/)
})
