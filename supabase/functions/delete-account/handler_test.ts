import { assertEquals } from '@std/assert'
import {
  type Apple,
  type AppleGrant,
  type Caller,
  createDeleteAccount,
  type DeleteAccountDeps,
  MAX_SIGN_IN_AGE_S,
} from './handler.ts'

const ID = '0f5d6a7e-3c1b-4c2d-9e8f-1a2b3c4d5e6f'
const NOW_S = 1_800_000_000

function setup(
  caller: Caller | null = { id: ID, signedInAt: NOW_S - 60, appleIds: [] },
  overrides: Partial<DeleteAccountDeps> = {},
) {
  const calls: string[] = []
  const handle = createDeleteAccount({
    auth: {
      caller: (token) => {
        calls.push(`auth ${token}`)
        return Promise.resolve(caller)
      },
    },
    avatars: {
      removeFolder: (id) => {
        calls.push(`photos ${id}`)
        return Promise.resolve()
      },
    },
    admin: {
      deleteUser: (id) => {
        calls.push(`user ${id}`)
        return Promise.resolve()
      },
    },
    now: () => NOW_S * 1000,
    ...overrides,
  })
  return { calls, handle }
}

function post(
  body: unknown = { action: 'delete_account' },
  token: string | null = 'tok',
) {
  return new Request('https://x/functions/v1/delete-account', {
    method: 'POST',
    headers: token ? { Authorization: `Bearer ${token}` } : {},
    body: JSON.stringify(body),
  })
}

Deno.test('deletes the photos, then the user', async () => {
  const { calls, handle } = setup()
  const res = await handle(post())
  assertEquals(res.status, 200)
  assertEquals(await res.json(), { deleted: true })
  assertEquals(calls, [
    'auth tok',
    `photos ${ID}`,
    `user ${ID}`,
    `photos ${ID}`,
  ])
  assertEquals(res.headers.get('Access-Control-Allow-Origin'), '*')
})

Deno.test('answers the web preflight', async () => {
  const { calls, handle } = setup()
  const res = await handle(
    new Request('https://x', { method: 'OPTIONS' }),
  )
  assertEquals(res.status, 204)
  assertEquals(calls, [])
})

Deno.test('refuses a missing, bad or odd token', async () => {
  for (
    const [caller, token] of [
      [null, 'tok'],
      [{ id: ID, signedInAt: NOW_S, appleIds: [] }, null],
      [{ id: '../other', signedInAt: NOW_S, appleIds: [] }, 'tok'],
    ] as const
  ) {
    const { calls, handle } = setup(caller)
    const res = await handle(post(undefined, token))
    assertEquals(res.status, 401)
    assertEquals(calls.filter((c) => !c.startsWith('auth')), [])
  }
})

Deno.test('deletes only when asked in so many words', async () => {
  const { calls, handle } = setup()
  assertEquals((await handle(post({}))).status, 400)
  assertEquals((await handle(post('delete_account'))).status, 400)
  assertEquals(
    (await handle(new Request('https://x', { method: 'GET' }))).status,
    405,
  )
  assertEquals(calls, ['auth tok', 'auth tok'])
})

Deno.test('asks for a fresh sign-in after a few minutes', async () => {
  for (
    const signedInAt of [
      NOW_S - MAX_SIGN_IN_AGE_S - 1,
      null,
      NOW_S + 3600,
    ]
  ) {
    const { calls, handle } = setup({ id: ID, signedInAt, appleIds: [] })
    const res = await handle(post())
    assertEquals(res.status, 403)
    assertEquals(await res.json(), { error: 'reauth_required' })
    assertEquals(calls, ['auth tok'])
  }
  const { handle } = setup({
    id: ID,
    signedInAt: NOW_S - MAX_SIGN_IN_AGE_S,
    appleIds: [],
  })
  assertEquals((await handle(post())).status, 200)
})

Deno.test('keeps the account when the photos stay', async () => {
  const { calls, handle } = setup(undefined, {
    avatars: { removeFolder: () => Promise.reject(new Error('down')) },
  })
  const res = await handle(post())
  assertEquals(res.status, 502)
  assertEquals(calls, ['auth tok'])
})

Deno.test('a failed user delete is a 502', async () => {
  const { handle } = setup(undefined, {
    admin: { deleteUser: () => Promise.reject(new Error('down')) },
  })
  assertEquals((await handle(post())).status, 502)
})

const APPLE_ID = '001234.abcd.1234'

/** A fake Apple: [grant] for any code, and every call in [calls]. */
function fakeApple(
  calls: string[],
  grant: AppleGrant | null | Error = {
    sub: APPLE_ID,
    token: 'refresh',
    tokenType: 'refresh_token',
  },
  revoke: () => Promise<void> = () => Promise.resolve(),
): Apple {
  return {
    exchange: (code) => {
      calls.push(`apple code ${code}`)
      return grant instanceof Error
        ? Promise.reject(grant)
        : Promise.resolve(grant)
    },
    revoke: (g) => {
      calls.push(`apple revoke ${g.token}`)
      return revoke()
    },
  }
}

function appleSetup(
  signedInAt: number | null,
  grant?: AppleGrant | null | Error,
  revoke?: () => Promise<void>,
) {
  const calls: string[] = []
  const { calls: rest, handle } = setup(
    { id: ID, signedInAt, appleIds: [APPLE_ID] },
    { apple: fakeApple(calls, grant, revoke) },
  )
  return { calls, rest, handle }
}

const appleBody = { action: 'delete_account', apple_code: 'c1' }

Deno.test('revokes the Apple token, then deletes the user', async () => {
  const { calls, rest, handle } = appleSetup(NOW_S - 60)
  const res = await handle(post(appleBody))
  assertEquals(res.status, 200)
  assertEquals(calls, ['apple code c1', 'apple revoke refresh'])
  assertEquals(rest, [
    'auth tok',
    `photos ${ID}`,
    `user ${ID}`,
    `photos ${ID}`,
  ])
})

Deno.test('a fresh Apple code counts as signing in again', async () => {
  const { calls, handle } = appleSetup(NOW_S - 3600)
  assertEquals((await handle(post(appleBody))).status, 200)
  assertEquals(calls, ['apple code c1', 'apple revoke refresh'])
  // Also when the session token does not say when it signed in.
  const unknown = appleSetup(null)
  assertEquals((await unknown.handle(post(appleBody))).status, 200)
})

Deno.test('a refused code or setup leaves it to the age check', async () => {
  // Refused: a used code, another client id, a bad key.
  const fresh = appleSetup(NOW_S - 60, null)
  assertEquals((await fresh.handle(post(appleBody))).status, 200)
  assertEquals(fresh.calls, ['apple code c1'])
  assertEquals(fresh.rest, [
    'auth tok',
    `photos ${ID}`,
    `user ${ID}`,
    `photos ${ID}`,
  ])

  const old = appleSetup(NOW_S - 3600, null)
  const res = await old.handle(post(appleBody))
  assertEquals(res.status, 403)
  assertEquals(await res.json(), { error: 'reauth_required' })
  assertEquals(old.rest, ['auth tok'])
})

Deno.test('Apple down deletes nothing', async () => {
  const { rest, handle } = appleSetup(NOW_S - 60, new Error('down'))
  const res = await handle(post(appleBody))
  assertEquals(res.status, 502)
  assertEquals(await res.json(), { error: 'apple_failed' })
  assertEquals(rest, ['auth tok'])
})

Deno.test('another Apple ID revokes nothing, the age check decides', async () => {
  const other: AppleGrant = {
    sub: 'someone.else',
    token: 'refresh',
    tokenType: 'refresh_token',
  }
  const fresh = appleSetup(NOW_S - 60, other)
  assertEquals((await fresh.handle(post(appleBody))).status, 200)
  assertEquals(fresh.calls, ['apple code c1'])

  const old = appleSetup(NOW_S - 3600, other)
  const res = await old.handle(post(appleBody))
  assertEquals(res.status, 403)
  assertEquals(await res.json(), { error: 'reauth_required' })
  assertEquals(old.rest, ['auth tok'])
})

Deno.test('no revoke when the user stays', async () => {
  const calls: string[] = []
  const { handle } = setup(
    { id: ID, signedInAt: NOW_S - 60, appleIds: [APPLE_ID] },
    {
      apple: fakeApple(calls),
      admin: { deleteUser: () => Promise.reject(new Error('down')) },
    },
  )
  assertEquals((await handle(post(appleBody))).status, 502)
  assertEquals(calls, ['apple code c1'])
})

Deno.test('a refused revoke still deletes the account', async () => {
  const { rest, handle } = appleSetup(
    NOW_S - 60,
    undefined,
    () => Promise.reject(new Error('refused')),
  )
  assertEquals((await handle(post(appleBody))).status, 200)
  assertEquals(rest, [
    'auth tok',
    `photos ${ID}`,
    `user ${ID}`,
    `photos ${ID}`,
  ])
})

Deno.test('without Apple secrets a code is ignored', async () => {
  const fresh = setup({ id: ID, signedInAt: NOW_S - 60, appleIds: [APPLE_ID] })
  assertEquals((await fresh.handle(post(appleBody))).status, 200)
  const old = setup({ id: ID, signedInAt: NOW_S - 3600, appleIds: [APPLE_ID] })
  assertEquals((await old.handle(post(appleBody))).status, 403)
})

Deno.test('no Apple call without a code', async () => {
  const { calls, handle } = appleSetup(NOW_S - 60)
  assertEquals((await handle(post())).status, 200)
  assertEquals(
    (await handle(post({ ...appleBody, apple_code: 7 }))).status,
    200,
  )
  assertEquals(calls, [])
})
