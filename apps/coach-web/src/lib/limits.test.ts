import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { LIMITS, MAX_STEPS } from './limits'

test('the iPhone app has the same limits', () => {
  const swift = readFileSync(resolve(__dirname, '../../../athlete-ios/RecBuddy/Lib/TextLimit.swift'), 'utf8')
  const found = Object.fromEntries([...swift.matchAll(/static let (\w+) = (\d+)/g)].map((m) => [m[1], Number(m[2])]))
  expect(found).toEqual({ ...LIMITS, steps: MAX_STEPS })
})
