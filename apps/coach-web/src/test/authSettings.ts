/** Answers the auth settings request that decides which Google and Apple
 *  buttons show; every other request goes through untouched. */
export function stubAuthSettings(external: Record<string, boolean> = { google: true, apple: true }) {
  const real = globalThis.fetch
  return vi.spyOn(globalThis, 'fetch').mockImplementation((input, init) =>
    String(input instanceof Request ? input.url : input).endsWith('/auth/v1/settings')
      ? Promise.resolve(new Response(JSON.stringify({ external })))
      : real(input, init))
}
