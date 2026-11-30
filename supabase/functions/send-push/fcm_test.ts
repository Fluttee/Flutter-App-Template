import { assert, assertEquals, assertRejects } from '@std/assert'
import { createFcm, parseServiceAccount, type ServiceAccount } from './fcm.ts'
import { createTokens } from './supabase.ts'

const NOW = 1_800_000_000_000
const MESSAGE = { title: 'Hi', body: 'There', data: { route: '/settings' } }

async function testAccount(): Promise<{
  account: ServiceAccount
  publicKey: CryptoKey
}> {
  const pair = await crypto.subtle.generateKey(
    {
      name: 'RSASSA-PKCS1-v1_5',
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: 'SHA-256',
    },
    true,
    ['sign', 'verify'],
  )
  const der = new Uint8Array(
    await crypto.subtle.exportKey('pkcs8', pair.privateKey),
  )
  const base64 = btoa(String.fromCharCode(...der)).replace(/(.{64})/g, '$1\n')
  return {
    account: {
      project_id: 'demo',
      client_email: 'push@demo.iam.gserviceaccount.com',
      private_key:
        `-----BEGIN PRIVATE KEY-----\n${base64}\n-----END PRIVATE KEY-----\n`,
    },
    publicKey: pair.publicKey,
  }
}

function decode(part: string): Uint8Array<ArrayBuffer> {
  const base64 = part.replace(/-/g, '+').replace(/_/g, '/')
  const text = atob(base64 + '='.repeat((4 - (base64.length % 4)) % 4))
  const bytes = new Uint8Array(text.length)
  for (let i = 0; i < text.length; i++) bytes[i] = text.charCodeAt(i)
  return bytes
}

type Call = { url: string; auth: string; body: string }

/** Answers token requests with a fresh token, sends with [sends] in turn. */
function fakeGoogle(sends: Response[]) {
  const calls: Call[] = []
  let tokens = 0
  const doFetch: typeof fetch = (input, init) => {
    const url = String(input)
    calls.push({
      url,
      auth: new Headers(init?.headers).get('authorization') ?? '',
      body: String(init?.body ?? ''),
    })
    if (url.startsWith('https://oauth2.googleapis.com/')) {
      tokens++
      return Promise.resolve(
        Response.json({ access_token: `access${tokens}`, expires_in: 3600 }),
      )
    }
    return Promise.resolve(
      sends.shift() ?? new Response(null, { status: 500 }),
    )
  }
  return { calls, doFetch, tokens: () => tokens }
}

const fcmError = (status: number, errorCode: string, message = '') =>
  Response.json({ error: { message, details: [{ errorCode }] } }, { status })

Deno.test('signs a JWT Google can check', async () => {
  const { account, publicKey } = await testAccount()
  const fcm = createFcm({ account, now: () => NOW })
  const [header, claims, signature] = (await fcm.assertion()).split('.')
  assert(
    await crypto.subtle.verify(
      'RSASSA-PKCS1-v1_5',
      publicKey,
      decode(signature),
      new TextEncoder().encode(`${header}.${claims}`),
    ),
  )
  const body = JSON.parse(new TextDecoder().decode(decode(claims)))
  assertEquals(body.iss, account.client_email)
  assertEquals(body.aud, 'https://oauth2.googleapis.com/token')
  assertEquals(body.exp - body.iat, 3600)
})

Deno.test('sends with one access token until it expires', async () => {
  const { account } = await testAccount()
  let now = NOW
  const google = fakeGoogle([
    new Response('{}'),
    new Response('{}'),
    new Response('{}'),
  ])
  const fcm = createFcm({ account, fetch: google.doFetch, now: () => now })
  assertEquals(
    await Promise.all([fcm.send('t1', MESSAGE), fcm.send('t2', MESSAGE)]),
    ['sent', 'sent'],
  )
  assertEquals(google.tokens(), 1)
  const send = google.calls.find((call) => call.url.includes('messages:send'))!
  assertEquals(
    send.url,
    'https://fcm.googleapis.com/v1/projects/demo/messages:send',
  )
  assertEquals(send.auth, 'Bearer access1')
  const message = JSON.parse(send.body).message
  assertEquals(message.notification, { title: 'Hi', body: 'There' })
  assertEquals(message.data, { route: '/settings' })

  now += 3600 * 1000
  await fcm.send('t3', MESSAGE)
  assertEquals(google.tokens(), 2)
})

Deno.test('tells a gone token from a failure', async () => {
  const { account } = await testAccount()
  const google = fakeGoogle([
    fcmError(404, 'UNREGISTERED'),
    fcmError(403, 'SENDER_ID_MISMATCH'),
    fcmError(
      400,
      'INVALID_ARGUMENT',
      'The registration token is not a valid FCM registration token',
    ),
    fcmError(400, 'INVALID_ARGUMENT', 'Invalid JSON payload'),
    fcmError(403, 'THIRD_PARTY_AUTH_ERROR'),
    // A wrong project id: the tokens are fine.
    new Response('Not Found', { status: 404 }),
  ])
  const fcm = createFcm({ account, fetch: google.doFetch, now: () => NOW })
  const results = []
  for (let i = 0; i < 6; i++) results.push(await fcm.send(`t${i}`, MESSAGE))
  assertEquals(results, [
    'unregistered',
    'unregistered',
    'unregistered',
    'failed',
    'failed',
    'failed',
  ])
})

Deno.test('a refused token is renewed once, a busy FCM tried twice', async () => {
  const { account } = await testAccount()
  const waits: number[] = []
  const google = fakeGoogle([
    new Response(null, { status: 401 }),
    new Response('{}'),
    new Response(null, { status: 429, headers: { 'Retry-After': '30' } }),
    new Response('{}'),
    new Response(null, { status: 503 }),
    new Response(null, { status: 503 }),
  ])
  const fcm = createFcm({
    account,
    fetch: google.doFetch,
    now: () => NOW,
    wait: (ms) => {
      waits.push(ms)
      return Promise.resolve()
    },
  })
  assertEquals(await fcm.send('t1', MESSAGE), 'sent')
  assertEquals(google.tokens(), 2)
  assertEquals(await fcm.send('t2', MESSAGE), 'sent')
  assertEquals(await fcm.send('t3', MESSAGE), 'failed')
  assertEquals(waits, [2000, 500])
})

Deno.test('a send that fails is a failure, a bad account a throw', async () => {
  const { account } = await testAccount()
  const offline = createFcm({
    account,
    fetch: (input) =>
      String(input).includes('oauth2')
        ? Promise.resolve(Response.json({ access_token: 'a' }))
        : Promise.reject(new TypeError('offline')),
  })
  assertEquals(await offline.send('t1', MESSAGE), 'failed')
  const refused = createFcm({
    account,
    fetch: () => Promise.resolve(new Response(null, { status: 400 })),
  })
  await assertRejects(() => refused.send('t1', MESSAGE))
})

Deno.test('reads a service account file', () => {
  assertEquals(parseServiceAccount(undefined), null)
  assertEquals(parseServiceAccount('{"project_id": "x"}'), null)
  assertEquals(
    parseServiceAccount(
      '{"project_id": "x", "client_email": "e", "private_key": "k"}',
    )?.project_id,
    'x',
  )
})

Deno.test('reads and deletes tokens with the secret key', async () => {
  const calls: { method: string; url: string; auth: string }[] = []
  const answers = [
    Response.json([
      { token: 't1', platform: 'ios', updated_at: '2026-11-30T10:00:00+00:00' },
      { token: 't2', platform: 'web', updated_at: '2026-11-30T10:00:00+00:00' },
    ]),
    new Response(null, { status: 204 }),
  ]
  const tokens = createTokens({
    url: 'https://ref.supabase.co/',
    serviceKey: 'secret',
    fetch: (input, init) => {
      calls.push({
        method: init?.method ?? 'GET',
        url: decodeURIComponent(String(input)),
        auth: new Headers(init?.headers).get('authorization') ?? '',
      })
      return Promise.resolve(answers.shift()!)
    },
  })
  assertEquals(await tokens.forUsers(['a', 'b']), [
    {
      token: 't1',
      platform: 'ios',
      updatedAt: Date.parse('2026-11-30T10:00:00Z'),
    },
  ])
  await tokens.remove('t1&x=1')
  assertEquals(calls[0].url.includes('user_id=in.(a,b)'), true)
  assertEquals(calls[1].method, 'DELETE')
  assertEquals(calls[1].url.endsWith('token=eq.t1&x=1'), true)
  assertEquals(calls[1].auth, 'Bearer secret')
})
