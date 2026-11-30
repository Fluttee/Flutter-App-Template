// FCM HTTP v1 over plain fetch: a service account signs a JWT (RS256, with
// WebCrypto), Google trades it for an access token, kept until it expires.

import { timedFetch } from '../_shared/timed_fetch.ts'
import type { Fcm, PushMessage, SendResult } from './handler.ts'

/** The fields of a service account key file that are used. */
export interface ServiceAccount {
  project_id: string
  client_email: string
  private_key: string
  token_uri?: string
}

/** The account in FCM_SERVICE_ACCOUNT, or null when it is not one. */
export function parseServiceAccount(
  text: string | undefined,
): ServiceAccount | null {
  if (!text) return null
  try {
    const account = JSON.parse(text)
    if (
      typeof account?.project_id === 'string' &&
      typeof account.client_email === 'string' &&
      typeof account.private_key === 'string'
    ) {
      return account
    }
  } catch {
    // Not JSON.
  }
  return null
}

export interface FcmConfig {
  account: ServiceAccount
  fetch?: typeof fetch
  /** Milliseconds since the epoch; [Date.now] unless given (tests). */
  now?: () => number
  /** Waits before a retry; a timer unless given (tests). */
  wait?: (ms: number) => Promise<void>
}

const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging'
const GOOGLE_TOKEN_URI = 'https://oauth2.googleapis.com/token'

/** The longest wait before the one retry of a busy answer. */
const MAX_RETRY_WAIT_MS = 2000

function base64url(bytes: Uint8Array | string): string {
  const data = typeof bytes === 'string'
    ? new TextEncoder().encode(bytes)
    : bytes
  let text = ''
  for (const byte of data) text += String.fromCharCode(byte)
  return btoa(text).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
}

function pemBytes(pem: string): Uint8Array<ArrayBuffer> {
  const body = atob(
    pem
      .replace(/-----(BEGIN|END) PRIVATE KEY-----/g, '')
      .replace(/\\n/g, '')
      .replace(/\s+/g, ''),
  )
  const bytes = new Uint8Array(body.length)
  for (let i = 0; i < body.length; i++) bytes[i] = body.charCodeAt(i)
  return bytes
}

/** The FCM error code of an answer's body, if it gives one. */
function fcmErrorCode(body: unknown): string | null {
  const details = (body as { error?: { details?: unknown } })?.error?.details
  if (!Array.isArray(details)) return null
  for (const detail of details) {
    const code = (detail as { errorCode?: unknown })?.errorCode
    if (typeof code === 'string') return code
  }
  return null
}

export function createFcm(config: FcmConfig): Fcm & {
  /** The JWT a token request sends; for tests. */
  assertion(): Promise<string>
} {
  const { account } = config
  const doFetch = timedFetch(config.fetch)
  const now = config.now ?? Date.now
  const wait = config.wait ??
    ((ms: number) => new Promise<void>((done) => setTimeout(done, ms)))
  const tokenUri = account.token_uri ?? GOOGLE_TOKEN_URI
  const sendUrl = `https://fcm.googleapis.com/v1/projects/${
    encodeURIComponent(account.project_id)
  }/messages:send`

  let key: Promise<CryptoKey> | null = null
  let access: { token: string; expiresAt: number } | null = null
  let pending: Promise<string> | null = null

  async function assertion(): Promise<string> {
    key ??= crypto.subtle.importKey(
      'pkcs8',
      pemBytes(account.private_key),
      { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
      false,
      ['sign'],
    )
    const iat = Math.floor(now() / 1000)
    const unsigned = `${
      base64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))
    }.${
      base64url(JSON.stringify({
        iss: account.client_email,
        scope: SCOPE,
        aud: tokenUri,
        iat,
        exp: iat + 3600,
      }))
    }`
    const signature = await crypto.subtle.sign(
      'RSASSA-PKCS1-v1_5',
      await key,
      new TextEncoder().encode(unsigned),
    )
    return `${unsigned}.${base64url(new Uint8Array(signature))}`
  }

  async function fetchAccessToken(): Promise<string> {
    const res = await doFetch(tokenUri, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion: await assertion(),
      }),
    })
    if (!res.ok) {
      await res.body?.cancel()
      throw new Error(`Google token request failed: ${res.status}`)
    }
    const body = await res.json()
    if (typeof body?.access_token !== 'string') {
      throw new Error('Google token answer without a token')
    }
    const life = typeof body.expires_in === 'number' ? body.expires_in : 3600
    // A minute early, so a token never runs out mid-send.
    access = { token: body.access_token, expiresAt: now() + (life - 60) * 1000 }
    return body.access_token
  }

  /** One token request at a time, shared by the sends waiting on it. */
  function accessToken(): Promise<string> {
    if (access && now() < access.expiresAt) return Promise.resolve(access.token)
    pending ??= fetchAccessToken().finally(() => {
      pending = null
    })
    return pending
  }

  function post(token: string, message: PushMessage, bearer: string) {
    return doFetch(sendUrl, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${bearer}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: message.title, body: message.body },
          data: message.data,
          // Shown at once, even in Doze. The icon and channel are the
          // app's defaults (AndroidManifest.xml).
          android: { priority: 'HIGH' },
          apns: { payload: { aps: { sound: 'default' } } },
        },
      }),
    })
  }

  async function send(
    token: string,
    message: PushMessage,
  ): Promise<SendResult> {
    let refreshed = false
    let retried = false
    for (;;) {
      // Throws on a bad key or project: every send would fail the same way,
      // so the caller hears of it.
      const bearer = await accessToken()
      let res: Response
      try {
        res = await post(token, message, bearer)
      } catch (error) {
        console.error('send-push: FCM call failed:', String(error))
        return 'failed'
      }
      if (res.ok) {
        await res.body?.cancel()
        return 'sent'
      }
      const body = await res.json().catch(() => null)
      const code = fcmErrorCode(body)
      // Only with the code: a bare 404 is a wrong project id, and would
      // wipe every token.
      if (code === 'UNREGISTERED') return 'unregistered'
      // A token FCM never issued: it will never work.
      if (
        res.status === 400 && code === 'INVALID_ARGUMENT' &&
        /registration token/i.test(String(body?.error?.message ?? ''))
      ) {
        return 'unregistered'
      }
      // The token belongs to another Firebase project.
      if (res.status === 403 && code === 'SENDER_ID_MISMATCH') {
        return 'unregistered'
      }
      if (res.status === 401 && !refreshed) {
        refreshed = true
        access = null
        continue
      }
      if ([429, 500, 503].includes(res.status) && !retried) {
        retried = true
        const after = Number(res.headers.get('retry-after'))
        await wait(
          Number.isFinite(after) && after > 0
            ? Math.min(after * 1000, MAX_RETRY_WAIT_MS)
            : 500,
        )
        continue
      }
      // A bad message (400) or a project set up wrong: kept, and logged.
      console.error(
        `send-push: FCM answered ${res.status} ${code ?? ''}`.trim(),
      )
      return 'failed'
    }
  }

  return { send, assertion }
}
