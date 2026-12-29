import { render, screen, fireEvent } from '@testing-library/react'
import { QueryClientProvider, QueryClient } from '@tanstack/react-query'
import { SettingsModal } from './SettingsModal'
import { UnitProvider } from '../../lib/useUnit'
import * as meMod from '../../lib/queries/me'
import * as rosterMod from '../../lib/queries/roster'

function wrap(ui: React.ReactNode) {
  return render(
    <QueryClientProvider client={new QueryClient()}>
      <UnitProvider>{ui}</UnitProvider>
    </QueryClientProvider>,
  )
}

function mockMe(data: Record<string, unknown>, athletes: unknown[] = []) {
  const update = { mutate: vi.fn(), isPending: false }
  const upload = { mutate: vi.fn(), isPending: false }
  const del = { mutate: vi.fn(), isPending: false }
  vi.spyOn(meMod, 'useMe').mockReturnValue({ data, isLoading: false } as any)
  vi.spyOn(meMod, 'useUpdateProfile').mockReturnValue(update as any)
  vi.spyOn(meMod, 'useUploadAvatar').mockReturnValue(upload as any)
  vi.spyOn(meMod, 'useDeleteAccount').mockReturnValue(del as any)
  vi.spyOn(rosterMod, 'useRoster').mockReturnValue({ data: athletes, isLoading: false } as any)
  return { update, upload, del }
}

test('shows profile/units/email/password and saves profile edits', () => {
  const { update } = mockMe({ name: 'Mara Whitlock', title: 'Head Coach', email: 'mara@recbuddy.app', initials: 'MW' })

  wrap(<SettingsModal open={true} onClose={() => {}} />)
  expect(screen.getByText('Settings')).toBeInTheDocument()
  expect(screen.getByLabelText('Name')).toHaveValue('Mara Whitlock')
  expect(screen.getByLabelText('Email')).toHaveValue('mara@recbuddy.app')
  expect(screen.getByRole('button', { name: /miles/i })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /kilometers/i })).toBeInTheDocument()
  expect(screen.getByLabelText('New password')).toBeInTheDocument()

  fireEvent.change(screen.getByLabelText('Name'), { target: { value: 'Mara W' } })
  fireEvent.click(screen.getByRole('button', { name: /save profile/i }))
  expect(update.mutate).toHaveBeenCalledWith(expect.objectContaining({ name: 'Mara W' }), expect.anything())
})

test('uploads a chosen photo and offers removal only when one exists', () => {
  const { update, upload } = mockMe({ name: 'Mara Whitlock', title: 'Head Coach', email: 'mara@recbuddy.app', initials: 'MW', avatar_url: 'https://x/avatar?v=1' })
  wrap(<SettingsModal open={true} onClose={() => {}} />)

  const file = new File(['x'], 'me.png', { type: 'image/png' })
  fireEvent.change(screen.getByLabelText('Upload photo'), { target: { files: [file] } })
  expect(upload.mutate).toHaveBeenCalledWith(file, expect.anything())

  fireEvent.click(screen.getByRole('button', { name: /remove/i }))
  expect(update.mutate).toHaveBeenCalledWith({ avatar_url: null }, expect.anything())
})

test('delete account requires confirm + password and warns about linked athletes', () => {
  const { del } = mockMe(
    { name: 'Mara Whitlock', title: 'Head Coach', email: 'mara@recbuddy.app', initials: 'MW' },
    [{ athlete: { id: 'a1' } }, { athlete: { id: 'a2' } }],
  )
  wrap(<SettingsModal open={true} onClose={() => {}} />)

  // Collapsed by default; nothing deletes without the confirm step.
  fireEvent.click(screen.getByRole('button', { name: /delete account/i }))
  expect(screen.getByText(/2 athletes/)).toBeInTheDocument() // roster warning
  const confirm = screen.getByRole('button', { name: /permanently delete/i })
  expect(confirm).toBeDisabled() // no password yet

  fireEvent.change(screen.getByLabelText('Confirm password'), { target: { value: 'hunter22' } })
  fireEvent.click(confirm)
  expect(del.mutate).toHaveBeenCalledWith('hunter22', expect.anything())
})

test('rejects non-image files without uploading', () => {
  const { upload } = mockMe({ name: 'Mara Whitlock', title: 'Head Coach', email: 'mara@recbuddy.app', initials: 'MW', avatar_url: null })
  wrap(<SettingsModal open={true} onClose={() => {}} />)

  const pdf = new File(['x'], 'doc.pdf', { type: 'application/pdf' })
  fireEvent.change(screen.getByLabelText('Upload photo'), { target: { files: [pdf] } })
  expect(upload.mutate).not.toHaveBeenCalled()
  expect(screen.getByText(/choose an image file/i)).toBeInTheDocument()
})

describe('accounts without a password (Google or Apple)', () => {
  const googleOnly = [{ provider: 'google', identity_id: 'g1' }]

  test('hide the password form and confirm deletion by signing in again', async () => {
    const sim = await import('../../lib/signInMethods')
    vi.spyOn(sim, 'useIdentities').mockReturnValue({ data: googleOnly } as any)
    const oauth = vi.spyOn(sim, 'signInWithProvider').mockResolvedValue()
    mockMe({ name: 'Mara Whitlock', title: 'Head Coach', email: 'mara@recbuddy.app', initials: 'MW' })
    wrap(<SettingsModal open={true} onClose={() => {}} />)

    expect(screen.queryByLabelText('New password')).not.toBeInTheDocument()
    fireEvent.click(screen.getByRole('button', { name: /delete account/i }))
    expect(screen.queryByLabelText('Confirm password')).not.toBeInTheDocument()
    expect(screen.queryByRole('button', { name: /permanently delete/i })).not.toBeInTheDocument()
    fireEvent.click(screen.getByRole('button', { name: /confirm with google/i }))
    expect(oauth).toHaveBeenCalledWith('google', '/coach?settings=delete')
  })

  test('after re-verifying, deletion opens armed and sends no password', async () => {
    const sim = await import('../../lib/signInMethods')
    vi.spyOn(sim, 'useIdentities').mockReturnValue({ data: googleOnly } as any)
    const { del } = mockMe({ name: 'Mara Whitlock', title: 'Head Coach', email: 'mara@recbuddy.app', initials: 'MW' })
    wrap(<SettingsModal open={true} onClose={() => {}} focus="delete" />)

    expect(screen.getByText('mara@recbuddy.app')).toBeInTheDocument()
    fireEvent.click(screen.getByRole('button', { name: /permanently delete/i }))
    expect(del.mutate).toHaveBeenCalledWith(undefined, expect.anything())
  })
})

test('coaches are hidden until they choose to be found', () => {
  const { update } = mockMe({ name: 'Mara Whitlock', email: 'mara@recbuddy.app', initials: 'MW', specialties: ['running'], listed_to_athletes: false })
  wrap(<SettingsModal open={true} onClose={() => {}} />)
  const find = screen.getByRole('checkbox', { name: /let athletes find me/i })
  expect(find).not.toBeChecked()
  fireEvent.change(screen.getByLabelText(/organization/i), { target: { value: 'Harbor Tri Club ' } })
  fireEvent.change(screen.getByLabelText(/bio/i), { target: { value: 'Ironman coach' } })
  fireEvent.change(screen.getByLabelText(/website/i), { target: { value: 'not a site' } })
  fireEvent.click(screen.getByRole('button', { name: /save profile/i }))
  expect(update.mutate).not.toHaveBeenCalled()
  expect(screen.getByText(/check the website address/i)).toBeInTheDocument()
  fireEvent.change(screen.getByLabelText(/website/i), { target: { value: 'harbortri.com' } })
  fireEvent.click(find); fireEvent.click(screen.getByRole('button', { name: 'Biking' }))
  fireEvent.click(screen.getByRole('button', { name: /save profile/i }))
  expect(update.mutate).toHaveBeenCalledWith({ name: 'Mara Whitlock', specialties: ['running', 'biking'], organization: 'Harbor Tri Club', website: 'https://harbortri.com', bio: 'Ironman coach', listed_to_athletes: true }, expect.anything())
})
