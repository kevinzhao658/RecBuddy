import { render, screen, fireEvent, waitFor, within } from '@testing-library/react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { CelebrateBar } from './CelebrateBar'
import { supabase } from '../../lib/supabase'
import * as meMod from '../../lib/queries/me'

const workout = { id: 'w1', athlete_id: 'a1' }
let sent: { emoji: string; coach_id: string; coach_name: string; created_at: string }[]
let sendError: { message: string } | null
let settings: { celebration_emojis: string[] } | null
const from = (emoji: string, coach = 'c1', name = 'Dani Brooks') => ({ emoji, coach_id: coach, coach_name: name, created_at: '' })

beforeEach(() => {
  sent = []; sendError = null; settings = { celebration_emojis: ['🎉', '🔥', '👏', '💪'] }
  vi.spyOn(meMod, 'useMe').mockReturnValue({ data: { id: 'c1' } } as any)
  vi.spyOn(supabase, 'rpc').mockImplementation(((fn: string, args: any) => {
    if (fn === 'workout_celebrations_for') return Promise.resolve({ data: [...sent], error: null })
    if (!sendError) sent.push(from(args.p_emoji))
    return Promise.resolve({ data: null, error: sendError })
  }) as any)
  vi.spyOn(supabase, 'from').mockReturnValue({ select: () => ({ eq: () => ({ maybeSingle: () => Promise.resolve({ data: settings, error: null }) }) }) } as any)
})

const show = (w = workout) => render(
  <QueryClientProvider client={new QueryClient({ defaultOptions: { queries: { retry: false } } })}>
    <CelebrateBar workout={w} athleteName="Maya Chen" />
  </QueryClientProvider>)
const button = (name: string) => screen.findByRole('button', { name })

test("shows the coach's saved emojis and sends one once", async () => {
  show()
  for (const e of ['🎉', '🔥', '👏', '💪']) expect(await button(`Celebrate with ${e}`)).toBeEnabled()
  fireEvent.click(await button('Celebrate with 🔥'))
  expect(await button('🔥 sent')).toBeDisabled()
  expect(await screen.findByText('Sent to Maya')).toBeInTheDocument()
  expect(await screen.findByText('From Dani Brooks')).toBeInTheDocument()
  expect(await button('Celebrate with 🎉')).toBeEnabled()
})

test('shows 🎉 when nothing is saved', async () => {
  settings = null
  show()
  expect(await button('Celebrate with 🎉')).toBeEnabled()
  expect(screen.queryByRole('button', { name: 'Celebrate with 🔥' })).not.toBeInTheDocument()
})

test('a failed send enables the button again and says so', async () => {
  sendError = { message: 'nope' }
  show()
  fireEvent.click(await button('Celebrate with 🎉'))
  expect(await screen.findByRole('alert')).toHaveTextContent("Couldn't send 🎉. Try again.")
  await waitFor(async () => expect(await button('Celebrate with 🎉')).toBeEnabled())
  expect(screen.queryByText('Sent to Maya')).not.toBeInTheDocument()
})

test('stays off the coach’s own workouts', async () => {
  show({ id: 'w1', athlete_id: 'c1' })
  await Promise.resolve()
  expect(screen.queryByRole('button')).not.toBeInTheDocument()
})

test('another emoji comes from the list or the box, once, and joins the row before the … button', async () => {
  show()
  fireEvent.click(await button('Choose another emoji'))
  const picker = screen.getByRole('dialog', { name: 'Choose another emoji' })
  fireEvent.keyDown(picker, { key: 'Escape' })
  expect(screen.queryByRole('dialog')).not.toBeInTheDocument()

  fireEvent.click(await button('Choose another emoji'))
  const box = within(screen.getByRole('dialog')).getByLabelText('Type or paste another emoji')
  fireEvent.change(box, { target: { value: 'hi' } })
  expect(screen.getByRole('dialog')).toBeInTheDocument()
  fireEvent.change(box, { target: { value: '🦄' } })
  expect(await button('🦄 sent')).toBeDisabled()
  expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
  expect(screen.getAllByRole('button').slice(-2).map((b) => b.getAttribute('aria-label'))).toEqual(['🦄 sent', 'Choose another emoji'])
  expect(await button('Choose another emoji')).toBeEnabled()
})

test('five is the most a coach can send', async () => {
  sent = ['🚀', '🦄', '💯', '🙌', '⭐️'].map((e) => from(e))
  show()
  expect(await button('Choose another emoji')).toBeDisabled()
  expect(await button('Celebrate with 🎉')).toBeDisabled()
})

test('shows up to four badges, then how many more there are', async () => {
  sent = [from('🎉'), from('🎉', 'c2', 'Marcus Hale'), from('👏'), from('🚀', 'c2', 'Marcus Hale'), from('❤️', 'c2', 'Marcus Hale'), from('💯', 'c2', 'Marcus Hale')]
  show()
  expect(await screen.findByLabelText('🎉, sent by 2 coaches')).toBeInTheDocument()
  expect(screen.getByText('From Dani Brooks and Marcus Hale')).toBeInTheDocument()
  expect(screen.queryByLabelText('💯')).not.toBeInTheDocument()
  fireEvent.click(await button('Show 1 more'))
  expect(screen.getByLabelText('💯')).toBeInTheDocument()
})
