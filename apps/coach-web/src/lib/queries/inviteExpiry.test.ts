import { expect, test } from 'vitest'
import { inviteExpiry } from './invites'

test('says when a code expires, by calendar day', () => {
  const now = new Date(2026, 11, 29, 21, 0)
  expect(inviteExpiry(new Date(2026, 11, 29, 23, 0).toISOString(), now)).toBe('Expires today')
  expect(inviteExpiry(new Date(2026, 11, 30, 1, 0).toISOString(), now)).toBe('Expires tomorrow')
  expect(inviteExpiry(new Date(2027, 0, 12, 21, 0).toISOString(), now)).toBe('Expires in 14 days')
  expect(inviteExpiry(new Date(2026, 11, 29, 20, 0).toISOString(), now)).toBe('Expired')
})
