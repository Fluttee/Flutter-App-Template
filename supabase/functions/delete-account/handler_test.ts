import { assertEquals } from '@std/assert'
import {
  type Caller,
  createDeleteAccount,
  type DeleteAccountDeps,
  MAX_SIGN_IN_AGE_S,
} from './handler.ts'

const ID = '0f5d6a7e-3c1b-4c2d-9e8f-1a2b3c4d5e6f'
const NOW_S = 1_800_000_000

function setup(
  caller: Caller | null = { id: ID, signedInAt: NOW_S - 60 },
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
      [{ id: ID, signedInAt: NOW_S }, null],
      [{ id: '../other', signedInAt: NOW_S }, 'tok'],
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
    const { calls, handle } = setup({ id: ID, signedInAt })
    const res = await handle(post())
    assertEquals(res.status, 403)
    assertEquals(await res.json(), { error: 'reauth_required' })
    assertEquals(calls, ['auth tok'])
  }
  const { handle } = setup({ id: ID, signedInAt: NOW_S - MAX_SIGN_IN_AGE_S })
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
