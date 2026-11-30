// Sends a push to some users' devices: for a server, a cron job or an
// admin tool, never an app. The caller shows the SEND_PUSH_SECRET.
// Tokens FCM says are gone are deleted, so the table does not grow stale.
// No provider import: the tokens and FCM come in as interfaces, wired by
// index.ts, so the tests run without a network.

export interface PushToken {
  token: string
  platform: 'android' | 'ios'
  /** When the app last registered it, in milliseconds since the epoch. */
  updatedAt: number
}

export interface Tokens {
  /** The devices of [userIds]. Throws when it could not read them. */
  forUsers(userIds: string[]): Promise<PushToken[]>
  /** Deletes a token. Throws when it could not. */
  remove(token: string): Promise<void>
}

/** What became of one message. */
export type SendResult =
  | 'sent'
  /** The token is gone (app removed, token replaced): delete it. */
  | 'unregistered'
  /** Not sent; the token may still work. */
  | 'failed'

export interface PushMessage {
  title: string
  body: string
  data: Record<string, string>
}

export interface Fcm {
  /** An error for this message is a `failed`. Throws only when FCM cannot
   *  be used at all (a bad service account). */
  send(token: string, message: PushMessage): Promise<SendResult>
}

export interface SendPushDeps {
  /** SEND_PUSH_SECRET. */
  secret: string
  tokens: Tokens
  fcm: Fcm
  /** Milliseconds since the epoch; [Date.now] unless given (tests). */
  now?: () => number
}

/** Users one call may reach. */
/** Users one call may reach; with 10 devices each, the token read stays
 *  under the REST API's 1000 rows. */
export const MAX_USERS = 50

/** A token the app has not registered for this long is deleted, unsent:
 *  the app registers again on every start, so its device is likely gone. */
export const STALE_MS = 60 * 24 * 60 * 60 * 1000

/** Messages in flight at once. */
const PARALLEL = 10

/** FCM allows 4 KB; this leaves room for its own keys. */
const MAX_PAYLOAD_BYTES = 3500

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

/** Keys FCM keeps for itself in `data`. */
function reserved(key: string): boolean {
  return ['from', 'notification', 'message_type', 'collapse_key']
    .includes(key) ||
    key.startsWith('google.') || key.startsWith('gcm.')
}

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  })
}

function bearer(req: Request): string | null {
  const match = /^Bearer\s+(.+)$/i.exec(req.headers.get('authorization') ?? '')
  return match ? match[1].trim() : null
}

/** Compares the hashes, so the time taken says nothing of the secret. */
async function sameSecret(given: string, secret: string): Promise<boolean> {
  const encoder = new TextEncoder()
  const [a, b] = await Promise.all(
    [given, secret].map((value) =>
      crypto.subtle.digest('SHA-256', encoder.encode(value))
    ),
  )
  const x = new Uint8Array(a)
  const y = new Uint8Array(b)
  let diff = 0
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i]
  return diff === 0
}

export interface SendPushRequest {
  userIds: string[]
  message: PushMessage
}

/** The request, or null when it is not one this function takes. */
export function parseRequest(body: unknown): SendPushRequest | null {
  if (typeof body !== 'object' || body === null) return null
  const { user_ids, title, body: text, data, route } = body as Record<
    string,
    unknown
  >
  if (
    !Array.isArray(user_ids) || user_ids.length === 0 ||
    user_ids.length > MAX_USERS ||
    !user_ids.every((id) => typeof id === 'string' && UUID.test(id))
  ) {
    return null
  }
  if (typeof title !== 'string' || typeof text !== 'string') return null
  if (!title.trim() && !text.trim()) return null
  const fields: Record<string, string> = {}
  if (data !== undefined) {
    if (typeof data !== 'object' || data === null || Array.isArray(data)) {
      return null
    }
    for (const [key, value] of Object.entries(data)) {
      // `route` has its own field, checked below.
      if (typeof value !== 'string' || reserved(key) || key === 'route') {
        return null
      }
      fields[key] = value
    }
  }
  if (route !== undefined) {
    // A screen of the app to open on a tap; the app checks it again.
    if (
      typeof route !== 'string' || !/^\/[A-Za-z0-9/_-]{0,200}$/.test(route)
    ) {
      return null
    }
    fields.route = route
  }
  const message = { title, body: text, data: fields }
  if (
    new TextEncoder().encode(JSON.stringify(message)).length > MAX_PAYLOAD_BYTES
  ) {
    return null
  }
  const userIds = [...new Set(user_ids.map((id) => id.toLowerCase()))]
  return { userIds, message }
}

/** Runs [task] on each item, at most [limit] at a time. */
async function eachLimited<T>(
  items: T[],
  limit: number,
  task: (item: T) => Promise<void>,
): Promise<void> {
  let next = 0
  const worker = async () => {
    while (next < items.length) await task(items[next++])
  }
  await Promise.all(
    Array.from({ length: Math.min(limit, items.length) }, worker),
  )
}

export function createSendPush(deps: SendPushDeps) {
  const { secret, tokens, fcm } = deps
  const now = deps.now ?? Date.now

  return async (req: Request): Promise<Response> => {
    if (req.method !== 'POST') {
      return json({ error: 'method_not_allowed' }, 405)
    }
    const given = bearer(req)
    if (!given || !(await sameSecret(given, secret))) {
      return json({ error: 'unauthorized' }, 401)
    }
    const request = parseRequest(await req.json().catch(() => null))
    if (!request) return json({ error: 'bad_request' }, 400)

    const devices = await tokens.forUsers(request.userIds)
    let sent = 0
    let failed = 0
    let removed = 0
    const remove = async (token: string) => {
      try {
        await tokens.remove(token)
        removed++
      } catch (error) {
        console.error('send-push: token not removed:', String(error))
      }
    }
    await eachLimited(devices, PARALLEL, async ({ token, updatedAt }) => {
      if (now() - updatedAt > STALE_MS) {
        await remove(token)
        return
      }
      const result = await fcm.send(token, request.message)
      if (result === 'sent') {
        sent++
        return
      }
      failed++
      if (result === 'unregistered') await remove(token)
    })
    return json({ sent, failed, removed })
  }
}
