import { assertEquals, assertRejects } from '@std/assert'
import { appleIds, createSupabase, signedInAt } from './supabase.ts'

const ID = '0f5d6a7e-3c1b-4c2d-9e8f-1a2b3c4d5e6f'

function token(claims: Record<string, unknown>): string {
  const part = btoa(JSON.stringify(claims))
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
  return `h.${part}.s`
}

type Call = { method: string; url: string; auth: string; body?: unknown }

/** A fetch that answers each call with the next of [answers]. */
function fakeFetch(answers: Response[]) {
  const calls: Call[] = []
  const doFetch: typeof fetch = (input, init) => {
    const headers = new Headers(init?.headers)
    calls.push({
      method: init?.method ?? 'GET',
      url: String(input),
      auth: headers.get('authorization') ?? '',
      body: init?.body ? JSON.parse(String(init.body)) : undefined,
    })
    return Promise.resolve(
      answers.shift() ?? new Response(null, { status: 500 }),
    )
  }
  return { calls, doFetch }
}

function supabase(doFetch: typeof fetch) {
  return createSupabase({
    url: 'https://ref.supabase.co/',
    apiKey: 'pub',
    serviceKey: 'secret',
    fetch: doFetch,
  })
}

/** An identity as `GET /auth/v1/user` sends it. */
const appleIdentity = {
  identity_id: '9b2c1d0e-1111-4222-8333-444455556666',
  id: 'a.1',
  user_id: ID,
  identity_data: { sub: 'a.1', email: 'email@example.com' },
  provider: 'apple',
  created_at: '2026-11-30T00:00:00Z',
}

Deno.test('signedInAt is the latest amr timestamp', () => {
  assertEquals(
    signedInAt({
      amr: [{ method: 'otp', timestamp: 5 }, { method: 'oauth', timestamp: 9 }],
    }),
    9,
  )
  assertEquals(signedInAt({}), null)
  assertEquals(signedInAt({ amr: [{ method: 'otp', timestamp: 'x' }] }), null)
  // A password or MFA factor set with a stolen token does not count.
  assertEquals(
    signedInAt({
      amr: [
        { method: 'otp', timestamp: 5 },
        { method: 'totp', timestamp: 50 },
        { method: 'password', timestamp: 60 },
      ],
    }),
    5,
  )
})

Deno.test('the Auth server checks the token', async () => {
  const jwt = token({ sub: ID, amr: [{ method: 'otp', timestamp: 7 }] })
  const { calls, doFetch } = fakeFetch([
    Response.json({
      id: ID,
      identities: [appleIdentity],
    }),
  ])
  assertEquals(await supabase(doFetch).auth.caller(jwt), {
    id: ID,
    signedInAt: 7,
    appleIds: ['a.1'],
  })
  assertEquals(calls[0].url, 'https://ref.supabase.co/auth/v1/user')
  assertEquals(calls[0].auth, `Bearer ${jwt}`)

  // Another user's id in the answer, or a refused token.
  const other = fakeFetch([
    Response.json({ id: 'someone' }),
    new Response(null, { status: 401 }),
    new Response(null, { status: 403 }),
  ])
  const s = supabase(other.doFetch)
  assertEquals(await s.auth.caller(jwt), null)
  assertEquals(await s.auth.caller(jwt), null)
  assertEquals(await s.auth.caller(jwt), null)

  // An outage is not the caller's fault.
  const down = fakeFetch([new Response(null, { status: 503 })])
  await assertRejects(() => supabase(down.doFetch).auth.caller(jwt))
})

Deno.test('removes every photo in the folder', async () => {
  const { calls, doFetch } = fakeFetch([
    Response.json([{ name: '1-a.jpg' }, { name: '2-b.png' }]),
    Response.json([]),
    Response.json([]),
  ])
  await supabase(doFetch).avatars.removeFolder(ID)
  assertEquals(calls.map((c) => `${c.method} ${c.url}`), [
    'POST https://ref.supabase.co/storage/v1/object/list/avatars',
    'DELETE https://ref.supabase.co/storage/v1/object/avatars',
    'POST https://ref.supabase.co/storage/v1/object/list/avatars',
  ])
  assertEquals(calls[0].body, { prefix: ID, limit: 100 })
  assertEquals(calls[1].body, { prefixes: [`${ID}/1-a.jpg`, `${ID}/2-b.png`] })
  assertEquals(calls[1].auth, 'Bearer secret')
})

Deno.test('a failed photo call throws', async () => {
  const list = fakeFetch([new Response(null, { status: 500 })])
  await assertRejects(() => supabase(list.doFetch).avatars.removeFolder(ID))
  const remove = fakeFetch([
    Response.json([{ name: '1-a.jpg' }]),
    new Response(null, { status: 500 }),
  ])
  await assertRejects(() => supabase(remove.doFetch).avatars.removeFolder(ID))
})

Deno.test('deletes the user, already gone is fine', async () => {
  const { calls, doFetch } = fakeFetch([
    new Response(null, { status: 200 }),
    new Response(null, { status: 404 }),
    new Response(null, { status: 500 }),
  ])
  const s = supabase(doFetch)
  await s.admin.deleteUser(ID)
  await s.admin.deleteUser(ID)
  await assertRejects(() => s.admin.deleteUser(ID))
  assertEquals(
    calls[0].url,
    `https://ref.supabase.co/auth/v1/admin/users/${ID}`,
  )
  assertEquals(calls[0].method, 'DELETE')
})

Deno.test('appleIds reads the Apple identities only', () => {
  assertEquals(
    appleIds([
      { ...appleIdentity, provider: 'google', id: 'g.1' },
      appleIdentity,
      { provider: 'apple', identity_data: { sub: 'a.2' } },
      null,
    ]),
    ['a.1', 'a.2'],
  )
  assertEquals(appleIds(undefined), [])
})
