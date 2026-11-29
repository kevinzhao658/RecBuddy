import { render, screen, fireEvent } from '@testing-library/react'
import { QueryClientProvider, QueryClient } from '@tanstack/react-query'
import { SignInMethods } from './SignInMethods'
import * as sim from '../../lib/signInMethods'
import * as meMod from '../../lib/queries/me'
import { supabase } from '../../lib/supabase'

afterEach(() => vi.restoreAllMocks())

function setup(identities: { provider: string; identity_id: string }[], enabled: sim.Provider[] = ['google', 'apple']) {
  const disconnect = { mutate: vi.fn(), isPending: false }
  vi.spyOn(sim, 'useEnabledProviders').mockReturnValue(enabled)
  vi.spyOn(sim, 'useIdentities').mockReturnValue({ data: identities } as any)
  vi.spyOn(sim, 'useDisconnectProvider').mockReturnValue(disconnect as any)
  vi.spyOn(meMod, 'useMe').mockReturnValue({ data: { email: 'mara@recbuddy.app' } } as any)
  const onMessage = vi.fn()
  render(<QueryClientProvider client={new QueryClient()}><SignInMethods onMessage={onMessage} /></QueryClientProvider>)
  return { disconnect, onMessage }
}

test('shows each way in and connects a missing provider', () => {
  const connect = vi.spyOn(sim, 'connectProvider').mockResolvedValue()
  setup([{ provider: 'email', identity_id: 'e' }, { provider: 'google', identity_id: 'g' }])

  expect(screen.getByText('On')).toBeInTheDocument()
  expect(screen.getByText('Connected')).toBeInTheDocument()
  fireEvent.click(screen.getByRole('button', { name: 'Connect Apple' }))
  expect(connect).toHaveBeenCalledWith('apple')
})

test('disconnects a provider when another way in remains', () => {
  const { disconnect } = setup([{ provider: 'email', identity_id: 'e' }, { provider: 'google', identity_id: 'g' }])
  fireEvent.click(screen.getByRole('button', { name: 'Disconnect Google' }))
  expect(disconnect.mutate).toHaveBeenCalledWith(expect.objectContaining({ provider: 'google' }), expect.anything())
})

test('a provider the backend has off is not offered, but a linked one can still be removed', () => {
  setup([{ provider: 'email', identity_id: 'e' }, { provider: 'google', identity_id: 'g' }], [])
  expect(screen.queryByRole('button', { name: 'Connect Apple' })).not.toBeInTheDocument()
  expect(screen.queryByText('Apple')).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Disconnect Google' })).toBeInTheDocument()
})

test('never offers to remove the only way in', () => {
  setup([{ provider: 'apple', identity_id: 'a' }])
  expect(screen.queryByRole('button', { name: /disconnect/i })).not.toBeInTheDocument()
})

test('an account without a password can set one by email', async () => {
  const reset = vi.spyOn(supabase.auth, 'resetPasswordForEmail').mockResolvedValue({ data: {}, error: null } as never)
  const { onMessage } = setup([{ provider: 'google', identity_id: 'g' }])
  fireEvent.click(screen.getByRole('button', { name: /set a password/i }))
  await vi.waitFor(() => expect(onMessage).toHaveBeenCalledWith(true, expect.stringMatching(/mara@recbuddy.app/)))
  expect(reset).toHaveBeenCalledWith('mara@recbuddy.app', expect.objectContaining({ redirectTo: expect.stringMatching(/\/reset-password$/) }))
})
