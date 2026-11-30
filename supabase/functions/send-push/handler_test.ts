import { assertEquals, assertRejects } from '@std/assert'
import {
  createSendPush,
  type Fcm,
  MAX_USERS,
  parseRequest,
  type PushToken,
  type SendResult,
  STALE_MS,
} from './handler.ts'

const A = '0f5d6a7e-3c1b-4c2d-9e8f-1a2b3c4d5e6f'
const B = '1f5d6a7e-3c1b-4c2d-9e8f-1a2b3c4d5e6f'
const SECRET = 's'.repeat(40)
const NOW = 1_800_000_000_000

function setup(
  devices: PushToken[] = [],
  results: Record<string, SendResult> = {},
) {
  const asked: string[][] = []
  const removed: string[] = []
  const sent: string[] = []
  const fcm: Fcm = {
    send: (token) => {
      sent.push(token)
      return Promise.resolve(results[token] ?? 'sent')
    },
  }
  const handle = createSendPush({
    secret: SECRET,
    tokens: {
      forUsers: (ids) => {
        asked.push(ids)
        return Promise.resolve(devices)
      },
      remove: (token) => {
        removed.push(token)
        return Promise.resolve()
      },
    },
    fcm,
    now: () => NOW,
  })
  return { asked, removed, sent, handle }
}

function post(body: unknown, secret: string | null = SECRET) {
  return new Request('https://x/functions/v1/send-push', {
    method: 'POST',
    headers: secret ? { Authorization: `Bearer ${secret}` } : {},
    body: JSON.stringify(body),
  })
}

const device = (token: string, age = 0): PushToken => ({
  token,
  platform: 'android',
  updatedAt: NOW - age,
})

Deno.test('only the secret may send', async () => {
  const { handle, asked } = setup()
  const body = { user_ids: [A], title: 'Hi', body: 'There' }
  assertEquals((await handle(post(body, null))).status, 401)
  assertEquals((await handle(post(body, `${SECRET}x`))).status, 401)
  assertEquals((await handle(post(body, 'short'))).status, 401)
  const get = new Request('https://x/', {
    headers: { Authorization: `Bearer ${SECRET}` },
  })
  assertEquals((await handle(get)).status, 405)
  assertEquals(asked.length, 0)
})

Deno.test('sends to every fresh device and prunes the gone ones', async () => {
  const { handle, asked, removed, sent } = setup(
    [device('t1'), device('t2'), device('old', STALE_MS + 1), device('t3')],
    { t2: 'unregistered', t3: 'failed' },
  )
  const res = await handle(
    post({ user_ids: [A, A.toUpperCase(), B], title: 'Hi', body: 'There' }),
  )
  assertEquals(res.status, 200)
  assertEquals(await res.json(), { sent: 1, failed: 2, removed: 2 })
  assertEquals(asked, [[A, B]])
  assertEquals(sent.sort(), ['t1', 't2', 't3'])
  assertEquals(removed.sort(), ['old', 't2'])
})

Deno.test('takes data and a route, as strings', () => {
  assertEquals(
    parseRequest({
      user_ids: [A],
      title: 'Hi',
      body: '',
      data: { kind: 'news' },
      route: '/settings',
    })?.message,
    { title: 'Hi', body: '', data: { kind: 'news', route: '/settings' } },
  )
})

Deno.test('turns down what FCM or the app would not take', () => {
  const ok = { user_ids: [A], title: 'Hi', body: 'There' }
  const bad: unknown[] = [
    null,
    { ...ok, user_ids: [] },
    { ...ok, user_ids: ['not-a-uuid'] },
    { ...ok, user_ids: Array(MAX_USERS + 1).fill(A) },
    { ...ok, title: 1 },
    { ...ok, title: ' ', body: '' },
    { ...ok, data: { n: 1 } },
    { ...ok, data: ['x'] },
    { ...ok, data: { from: 'x' } },
    { ...ok, data: { 'google.x': 'x' } },
    { ...ok, data: { 'gcm.x': 'x' } },
    { ...ok, data: { route: 'https://evil.example.com' } },
    { ...ok, route: 'https://evil.example.com' },
    { ...ok, route: '/../x' },
    { ...ok, body: 'x'.repeat(4000) },
  ]
  for (const body of bad) {
    assertEquals(parseRequest(body), null, JSON.stringify(body))
  }
  assertEquals(parseRequest(ok)?.userIds, [A])
})

Deno.test('a broken service account is an error, not a 200', async () => {
  const handle = createSendPush({
    secret: SECRET,
    tokens: {
      forUsers: () => Promise.resolve([device('t1')]),
      remove: () => Promise.resolve(),
    },
    fcm: { send: () => Promise.reject(new Error('invalid_grant')) },
    now: () => NOW,
  })
  await assertRejects(() =>
    handle(post({ user_ids: [A], title: 'Hi', body: 'There' }))
  )
})

Deno.test('a bad body is a 400 and sends nothing', async () => {
  const { handle, sent } = setup([device('t1')])
  assertEquals((await handle(post({ user_ids: [A] }))).status, 400)
  assertEquals(sent.length, 0)
})
