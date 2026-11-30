import 'dotenv/config'
import { describe, it, expect } from 'vitest'
import { randomUUID } from 'node:crypto'
import { admin } from './helpers'

async function profileNameFor(meta: Record<string, unknown>, email = `${randomUUID()}@test.recbuddy.app`) {
  const { data, error } = await admin().auth.admin.createUser({ email, email_confirm: true, user_metadata: meta })
  if (error) throw error
  const { data: p } = await admin().from('profiles').select('name').eq('id', data.user!.id).single()
  return p!.name as string
}

describe('profile name for new accounts', () => {
  it('uses `name` from our email signup', async () => {
    expect(await profileNameFor({ name: 'Email Signup', full_name: 'Ignored' })).toBe('Email Signup')
  })

  it('uses `full_name` from Google or Apple when there is no `name`', async () => {
    expect(await profileNameFor({ full_name: 'Jane Runner' })).toBe('Jane Runner')
    expect(await profileNameFor({ name: '  ', full_name: 'Blank Name' })).toBe('Blank Name')
  })

  it('falls back to the email prefix', async () => {
    expect(await profileNameFor({}, `prefix-${randomUUID().slice(0, 8)}@test.recbuddy.app`)).toMatch(/^prefix-/)
  })
})
