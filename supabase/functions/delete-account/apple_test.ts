import { assert, assertEquals, assertRejects } from '@std/assert'
import { base64url, jwtClaims } from '../_shared/jwt.ts'
import { appleConfigFromEnv, createApple } from './apple.ts'

const NOW_S = 1_800_000_000

/** A P-256 key pair, the private half as a .p8 PEM. */
async function p8() {
  const pair = await crypto.subtle.generateKey(
    { name: 'ECDSA', namedCurve: 'P-256' },
    true,
    ['sign', 'verify'],
  )
  const der = new Uint8Array(
    await crypto.subtle.exportKey('pkcs8', pair.privateKey),
  )
  const body = btoa(String.fromCharCode(...der)).replace(/(.{64})/g, '$1\n')
  const pem = `-----BEGIN PRIVATE KEY-----\n${body}\n-----END PRIVATE KEY-----`
  return { pem, publicKey: pair.publicKey }
}

function idToken(claims: Record<string, unknown>): string {
  return `h.${base64url(JSON.stringify(claims))}.s`
}

type Call = { url: string; form: URLSearchParams }

function fakeFetch(answers: Response[]) {
  const calls: Call[] = []
  const doFetch: typeof fetch = (input, init) => {
    calls.push({
      url: String(input),
      form: new URLSearchParams(String(init?.body)),
    })
    return Promise.resolve(
      answers.shift() ?? new Response(null, { status: 500 }),
    )
  }
  return { calls, doFetch }
}

async function apple(answers: Response[] = []) {
  const { pem, publicKey } = await p8()
  const { calls, doFetch } = fakeFetch(answers)
  const client = createApple({
    teamId: 'TEAM',
    keyId: 'KEY',
    privateKey: pem,
    clientId: 'com.example.app',
    fetch: doFetch,
    now: () => NOW_S * 1000,
  })
  return { calls, client, publicKey, pem }
}

const goodToken = idToken({
  iss: 'https://appleid.apple.com',
  aud: 'com.example.app',
  sub: 'a.1',
})

Deno.test('the client secret is an ES256 JWT Apple can check', async () => {
  const { client, publicKey } = await apple()
  const secret = await client.clientSecret()
  const [header, claims, signature] = secret.split('.')
  assertEquals(jwtClaims(`x.${header}.x`), { alg: 'ES256', kid: 'KEY' })
  assertEquals(jwtClaims(secret), {
    iss: 'TEAM',
    iat: NOW_S,
    exp: NOW_S + 300,
    aud: 'https://appleid.apple.com',
    sub: 'com.example.app',
  })
  const raw = Uint8Array.from(
    atob(signature.replace(/-/g, '+').replace(/_/g, '/')),
    (c) => c.charCodeAt(0),
  )
  assertEquals(raw.length, 64)
  assert(
    await crypto.subtle.verify(
      { name: 'ECDSA', hash: 'SHA-256' },
      publicKey,
      raw,
      new TextEncoder().encode(`${header}.${claims}`),
    ),
  )
})

Deno.test('a one-line key with literal \\n works', async () => {
  const { pem } = await p8()
  const client = createApple({
    teamId: 'T',
    keyId: 'K',
    privateKey: pem.replace(/\n/g, '\\n'),
    clientId: 'c',
  })
  assert((await client.clientSecret()).split('.').length === 3)
})

Deno.test('trades a code for the refresh token', async () => {
  const { calls, client } = await apple([
    Response.json({
      access_token: 'acc',
      refresh_token: 'ref',
      id_token: goodToken,
    }),
  ])
  assertEquals(await client.exchange('c1'), {
    sub: 'a.1',
    token: 'ref',
    tokenType: 'refresh_token',
  })
  assertEquals(calls[0].url, 'https://appleid.apple.com/auth/token')
  assertEquals(calls[0].form.get('client_id'), 'com.example.app')
  assertEquals(calls[0].form.get('code'), 'c1')
  assertEquals(calls[0].form.get('grant_type'), 'authorization_code')
  assert(calls[0].form.get('client_secret')?.split('.').length === 3)
})

Deno.test('the access token when there is no refresh token', async () => {
  const { client } = await apple([
    Response.json({ access_token: 'acc', id_token: goodToken }),
  ])
  assertEquals(await client.exchange('c1'), {
    sub: 'a.1',
    token: 'acc',
    tokenType: 'access_token',
  })
})

Deno.test('a refused code or setup is null, Apple down throws', async () => {
  const { client } = await apple([
    Response.json({ error: 'invalid_grant' }, { status: 400 }),
    Response.json({ error: 'invalid_client' }, { status: 400 }),
    new Response(null, { status: 503 }),
    new Response(null, { status: 429 }),
  ])
  assertEquals(await client.exchange('c1'), null)
  assertEquals(await client.exchange('c1'), null)
  await assertRejects(() => client.exchange('c1'))
  await assertRejects(() => client.exchange('c1'))
})

Deno.test('a bad key is null, with no call to Apple', async () => {
  const { calls, doFetch } = fakeFetch([])
  const client = createApple({
    teamId: 'T',
    keyId: 'K',
    privateKey: 'not a key',
    clientId: 'c',
    fetch: doFetch,
  })
  assertEquals(await client.exchange('c1'), null)
  assertEquals(calls, [])
  await assertRejects(() =>
    client.revoke({
      sub: 'a.1',
      token: 'r',
      tokenType: 'refresh_token',
    })
  )
})

Deno.test('an id token for another app or issuer is null', async () => {
  for (
    const claims of [
      { iss: 'https://evil', aud: 'com.example.app', sub: 'a.1' },
      { iss: 'https://appleid.apple.com', aud: 'other.app', sub: 'a.1' },
      { iss: 'https://appleid.apple.com', aud: 'com.example.app' },
    ]
  ) {
    const { client } = await apple([
      Response.json({ refresh_token: 'r', id_token: idToken(claims) }),
    ])
    assertEquals(await client.exchange('c1'), null)
  }
  const { client } = await apple([Response.json({ id_token: goodToken })])
  assertEquals(await client.exchange('c1'), null)
})

Deno.test('revokes with the token and its type', async () => {
  const { calls, client } = await apple([
    new Response(null, { status: 200 }),
    new Response(null, { status: 400 }),
  ])
  const grant = {
    sub: 'a.1',
    token: 'ref',
    tokenType: 'refresh_token',
  } as const
  await client.revoke(grant)
  assertEquals(calls[0].url, 'https://appleid.apple.com/auth/revoke')
  assertEquals(calls[0].form.get('token'), 'ref')
  assertEquals(calls[0].form.get('token_type_hint'), 'refresh_token')
  assertEquals(calls[0].form.get('client_id'), 'com.example.app')
  await assertRejects(() => client.revoke(grant))
})

Deno.test('the config needs every secret', () => {
  const env: Record<string, string> = {
    APPLE_TEAM_ID: 'T',
    APPLE_KEY_ID: 'K',
    APPLE_PRIVATE_KEY: 'P',
    APPLE_BUNDLE_ID: 'B',
  }
  assertEquals(appleConfigFromEnv((n) => env[n]), {
    teamId: 'T',
    keyId: 'K',
    privateKey: 'P',
    clientId: 'B',
  })
  assertEquals(
    appleConfigFromEnv((n) => n === 'APPLE_KEY_ID' ? ' ' : env[n]),
    null,
  )
})
