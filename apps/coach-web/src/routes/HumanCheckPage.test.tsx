import { render, act } from '@testing-library/react'
import HumanCheckPage from './HumanCheckPage'

test('hands the token to the iPhone app', () => {
  const post = vi.fn(); let solve = (_: string) => {}
  Object.assign(window, {
    webkit: { messageHandlers: { humanCheck: { postMessage: post } } },
    turnstile: { render: (_: unknown, o: any) => { solve = o.callback; return 'w' }, remove: () => {} },
  })
  render(<HumanCheckPage />)
  act(() => solve('tok'))
  expect(post).toHaveBeenCalledWith('tok')
})
