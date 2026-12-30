import 'dotenv/config'
import { describe, it, expect, beforeAll } from 'vitest'
import { randomUUID } from 'node:crypto'
import { admin, anon, createAndSignIn } from './helpers'
import { LIMITS } from '../../apps/coach-web/src/lib/limits'

// A tag in every name, so searches only meet this run's people.
const tag = randomUUID().slice(0, 8)
type Person = Awaited<ReturnType<typeof createAndSignIn>>

async function coach(name: string, listed = true): Promise<Person> {
  const c = await createAndSignIn({ role: 'coach', name: `${name} ${tag}` })
  const { error } = await c.client.from('profiles').update({ listed_to_athletes: listed, specialties: ['running', 'biking'] }).eq('id', c.id)
  if (error) throw error
  return c
}
const athlete = (name: string) => createAndSignIn({ role: 'athlete', name })
const find = async (p: Person, q: string) => ((await p.client.rpc('find_coaches', { p_query: q })).data ?? []) as any[]
const ask = (p: Person, coachId: string) => p.client.rpc('request_coach', { p_coach_id: coachId })
const waiting = async (p: Person) => ((await p.client.rpc('my_link_requests')).data ?? []) as any[]
const answer = (p: Person, id: string, accept: boolean) => p.client.rpc('respond_link_request', { p_id: id, p_accept: accept })
const link = async (coachId: string, athleteId: string) =>
  (await admin().from('coach_athlete').select('relationship,permission').eq('coach_id', coachId).eq('athlete_id', athleteId).maybeSingle()).data

describe('find_coaches', () => {
  let jo: Person, listed: Person, hidden: Person
  beforeAll(async () => {
    jo = await athlete('Jo Runner'); listed = await coach('Lista Open'); hidden = await coach('Lista Hidden', false)
  })

  it('finds only coaches who chose to be listed, without their email', async () => {
    const rows = await find(jo, tag)
    expect(rows.map((r) => r.id)).toEqual([listed.id])
    expect(rows[0]).toMatchObject({ specialties: ['running', 'biking'], request_id: null, connected: false })
    expect(rows[0]).not.toHaveProperty('email')
  })
  it('finds coaches by organization', async () => {
    const c = await coach('Clubby'); const club = `Harbor ${randomUUID().slice(0, 8)}`
    expect((await c.client.from('profiles').update({ organization: club }).eq('id', c.id)).error).toBeNull()
    expect(await find(jo, club.toUpperCase())).toMatchObject([{ id: c.id, organization: club }])
    expect((await c.client.from('profiles').update({ organization: 'x'.repeat(LIMITS.organization + 1) }).eq('id', c.id)).error).not.toBeNull()
  })
  it('limits the bio and website, and refuses blocked language', async () => {
    const c = await coach('Wordy')
    const save = (patch: object) => c.client.from('profiles').update(patch).eq('id', c.id)
    const site = (n: number) => 'https://a.co/' + 'x'.repeat(n - 13)
    expect((await save({ bio: 'x'.repeat(LIMITS.bio), website: site(LIMITS.website) })).error).toBeNull()
    expect((await find(jo, `Wordy ${tag}`))[0]).toMatchObject({ bio: 'x'.repeat(LIMITS.bio), website: site(LIMITS.website) })
    for (const patch of [{ bio: 'x'.repeat(LIMITS.bio + 1) }, { website: site(LIMITS.website + 1) }, { website: 'javascript:alert(1)' }, { website: 'harbor' }])
      expect((await save(patch)).error).not.toBeNull()
    const { data } = await admin().from('blocked_terms').select('*').limit(1)
    const term = Object.values(data?.[0] ?? {}).find((v) => typeof v === 'string') as string
    expect((await save({ bio: `I am ${term} here` })).error!.message).toMatch(/isn't allowed/)
  })
  it('hides coaches until they turn it on', async () => {
    const fresh = await createAndSignIn({ role: 'coach', name: `Quiet ${tag}` })
    const { data } = await fresh.client.from('profiles').select('listed_to_athletes').eq('id', fresh.id).single()
    expect(data!.listed_to_athletes).toBe(false)
  })
  it('needs two letters and treats wildcards as text', async () => {
    expect(await find(jo, 'L')).toEqual([])
    expect(await find(jo, '%%')).toEqual([])
    expect(await find(jo, '__')).toEqual([])
  })
  it('leaves out suspended and blocked coaches', async () => {
    const gone = await coach('Suspended'); const blocked = await coach('Blocked')
    await admin().from('profiles').update({ suspended_at: new Date().toISOString() }).eq('id', gone.id)
    await admin().from('user_blocks').insert({ blocker_id: jo.id, blocked_id: blocked.id })
    const ids = (await find(jo, tag)).map((r) => r.id)
    expect(ids).not.toContain(gone.id); expect(ids).not.toContain(blocked.id)
    expect((await ask(jo, blocked.id)).error).not.toBeNull()
  })
  it('is for signed-in people, and athletes cannot use the co-coach search', async () => {
    expect((await anon().rpc('find_coaches', { p_query: tag })).error).not.toBeNull()
    expect((await jo.client.rpc('search_coaches', { p_query: tag })).data).toEqual([])
    expect(((await listed.client.rpc('search_coaches', { p_query: tag })).data as any[]).map((r) => r.id)).toContain(hidden.id)
  })
})

describe('request_coach', () => {
  it('lets someone who only coaches ask, which makes them an athlete too', async () => {
    const asker = await coach('Only Coaches'), other = await coach('Asked Coach')
    await admin().from('profiles').update({ is_athlete: false }).eq('id', asker.id)
    const { error } = await ask(asker, other.id)
    expect(error).toBeNull()
    const { data } = await admin().from('profiles').select('is_coach, is_athlete').eq('id', asker.id).single()
    expect(data).toEqual({ is_coach: true, is_athlete: true })
  })

  it('shares nothing until the coach accepts, then makes them head coach', async () => {
    const jo = await athlete('Jo Asks'); const c = await coach('Accepts')
    expect((await ask(jo, c.id)).error).toBeNull()
    expect((await find(jo, tag)).find((r) => r.id === c.id).request_id).toEqual(expect.any(String))
    expect(await link(c.id, jo.id)).toBeNull()
    expect((await c.client.from('workouts').select('id').eq('athlete_id', jo.id)).data).toEqual([])
    const [r] = await waiting(c)
    expect(r).toMatchObject({ kind: 'athlete_ask', athlete_id: jo.id, requester_name: 'Jo Asks', requester_initials: 'JA' })
    expect((await answer(jo, r.id, true)).error).not.toBeNull()      // not theirs to accept
    expect((await answer(c, r.id, true)).error).toBeNull()
    expect(await link(c.id, jo.id)).toEqual({ relationship: 'head', permission: 'admin' })
    expect((await find(jo, tag)).find((x) => x.id === c.id)).toMatchObject({ connected: true, request_id: null })
    expect((await ask(jo, c.id)).error!.message).toMatch(/already/)
  })
  it('declining removes the request and links nobody', async () => {
    const jo = await athlete('Jo Declined'); const c = await coach('Declines')
    await ask(jo, c.id); const [r] = await waiting(c)
    expect((await answer(c, r.id, false)).error).toBeNull()
    expect(await link(c.id, jo.id)).toBeNull(); expect(await waiting(c)).toEqual([])
  })
  it('makes a second coach an assistant, even when both were asked first', async () => {
    const jo = await athlete('Jo Two'); const a = await coach('First'); const b = await coach('Second')
    await ask(jo, a.id); await ask(jo, b.id)
    await answer(a, (await waiting(a))[0].id, true)
    expect((await answer(b, (await waiting(b))[0].id, true)).error).toBeNull()
    expect(await link(b.id, jo.id)).toEqual({ relationship: 'assistant', permission: 'edit' })
  })
  it('refuses hidden coaches, athletes, and yourself', async () => {
    const jo = await athlete('Jo Refused'); const h = await coach('Hides', false); const other = await athlete('Other')
    const self = await coach('Self')
    for (const [p, id] of [[jo, h.id], [jo, other.id], [self, self.id]] as const) expect((await ask(p, id)).error).not.toBeNull()
  })
  it('can be taken back, and stops at ten waiting', async () => {
    const jo = await athlete('Jo Many')
    const coaches = await Promise.all(Array.from({ length: 11 }, (_, i) => coach(`Many${i}`)))
    for (const c of coaches.slice(0, 10)) expect((await ask(jo, c.id)).error).toBeNull()
    expect((await ask(jo, coaches[0].id)).error).toBeNull()           // asking again changes nothing
    expect((await ask(jo, coaches[10].id)).error!.message).toMatch(/10/)
    const [r] = await waiting(coaches[0])
    expect((await jo.client.rpc('cancel_link_request', { p_id: r.id })).error).toBeNull()
    expect((await ask(jo, coaches[10].id)).error).toBeNull()
  })
  it('points to the coach\'s own request when they asked first', async () => {
    const jo = await athlete('Jo Asked'); const c = await coach('AskedFirst')
    await c.client.rpc('coach_add_athlete', { p_athlete_id: jo.id, p_relationship: 'head' })
    expect((await ask(jo, c.id)).error!.message).toMatch(/already asked/)
  })
  it('goes away if either blocks the other', async () => {
    const jo = await athlete('Jo Blocks'); const c = await coach('GetsBlocked')
    await ask(jo, c.id); await admin().from('user_blocks').insert({ blocker_id: jo.id, blocked_id: c.id })
    expect(await waiting(c)).toEqual([])
  })
})

describe('specialties', () => {
  it('takes only known ones, and coaching itself stays locked', async () => {
    const c = await coach('Spec')
    expect((await c.client.from('profiles').update({ specialties: ['swimming', 'other'] }).eq('id', c.id)).error).toBeNull()
    expect((await c.client.from('profiles').update({ specialties: ['wizardry'] }).eq('id', c.id)).error).not.toBeNull()
    expect((await c.client.from('profiles').update({ specialties: ['running', 'running'] }).eq('id', c.id)).error).not.toBeNull()
    const jo = await athlete('Jo Sneaky')
    expect((await jo.client.from('profiles').update({ is_coach: true }).eq('id', jo.id)).error).not.toBeNull()
  })
})
