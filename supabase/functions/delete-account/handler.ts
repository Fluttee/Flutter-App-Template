// Deletes the caller's account: their profile photos, then the auth user,
// then any photo uploaded in between.
// The profile goes with the user (`on delete cascade`, supabase/migrations).
// Only within MAX_SIGN_IN_AGE_S of a sign-in, so a phone left signed in is
// not enough: the app asks the user to sign in again and retries.
// An Apple user's app sends a fresh code from Apple's sheet (`apple_code`):
// its tokens are revoked (App Store guideline 5.1.1(v)), and the code,
// valid five minutes, counts as signing in again.
// No provider import: auth, storage, Apple and the admin call come in as
// interfaces, wired by index.ts, so the tests run without a network.

/** The caller, from a token the server has checked. */
export interface Caller {
  id: string
  /** When the session signed in, in seconds since the epoch (the latest
   *  `amr` timestamp); null when the token does not say. A token refresh
   *  keeps it. */
  signedInAt: number | null
  /** The `sub` of each Apple ID linked to the user. */
  appleIds: readonly string[]
}

/** The user's Apple tokens, from an authorization code. */
export interface AppleGrant {
  /** The Apple ID the code is for. */
  sub: string
  token: string
  tokenType: 'refresh_token' | 'access_token'
}

export interface Apple {
  /** Trades a code from the app's Apple sheet for tokens; null, logged,
   *  when Apple refuses the code or the setup (a retry would not help).
   *  Throws when Apple could not be reached or is down. */
  exchange(code: string): Promise<AppleGrant | null>
  /** Revokes the grant's token. Throws when Apple refused. */
  revoke(grant: AppleGrant): Promise<void>
}

export interface Auth {
  /** The user of [token]; null for a bad, expired or signed-out token.
   *  Throws when the check itself fails. */
  caller(token: string): Promise<Caller | null>
}

export interface Avatars {
  /** Deletes every file in the user's folder. Throws when it could not. */
  removeFolder(userId: string): Promise<void>
}

export interface Admin {
  /** Deletes the auth user. A user already gone is not an error. */
  deleteUser(userId: string): Promise<void>
}

export interface DeleteAccountDeps {
  auth: Auth
  avatars: Avatars
  admin: Admin
  /** Null when the APPLE_* secrets are not set: a code is then ignored. */
  apple?: Apple | null
  /** Milliseconds since the epoch; [Date.now] unless given (tests). */
  now?: () => number
}

/** How long after a sign-in the account may be deleted. */
export const MAX_SIGN_IN_AGE_S = 10 * 60

/** A clock a little ahead of the server's still counts as now. */
const CLOCK_SKEW_S = 60

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

/** The web app calls from its own origin; the token is the only key. */
export const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
  })
}

function bearer(req: Request): string | null {
  const match = /^Bearer\s+(.+)$/i.exec(req.headers.get('authorization') ?? '')
  return match ? match[1].trim() : null
}

export function createDeleteAccount(deps: DeleteAccountDeps) {
  const { auth, avatars, admin, apple } = deps
  const now = deps.now ?? Date.now

  return async (req: Request): Promise<Response> => {
    if (req.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS })
    }
    if (req.method !== 'POST') {
      return json({ error: 'method_not_allowed' }, 405)
    }
    const token = bearer(req)
    const caller = token ? await auth.caller(token) : null
    // A user id is a UUID, so the folder never reaches another user's.
    if (!caller || !UUID.test(caller.id)) {
      return json({ error: 'unauthorized' }, 401)
    }
    // Asked for in so many words, so a stray call deletes nothing.
    const body = await req.json().catch(() => null)
    if (body?.action !== 'delete_account') {
      return json({ error: 'bad_request' }, 400)
    }
    const code = typeof body.apple_code === 'string' && body.apple_code
      ? body.apple_code
      : null
    let grant: AppleGrant | null = null
    if (code !== null && !apple) {
      console.error('delete-account: APPLE_* secrets not set, token kept')
    } else if (code !== null && apple) {
      let exchanged: AppleGrant | null
      try {
        exchanged = await apple.exchange(code)
      } catch (error) {
        console.error('delete-account: Apple code not traded:', String(error))
        return json({ error: 'apple_failed' }, 502)
      }
      // No token (a refused code or setup), or the phone's Apple ID is not
      // the account's: nothing to revoke here, and no proof of a sign-in.
      // The age check decides, so the user can still delete (TN3194).
      if (exchanged && caller.appleIds.includes(exchanged.sub)) {
        grant = exchanged
      } else if (exchanged) {
        console.error('delete-account: the code is for another Apple ID')
      }
    }
    const age = caller.signedInAt === null
      ? null
      : now() / 1000 - caller.signedInAt
    if (
      !grant &&
      (age === null || age > MAX_SIGN_IN_AGE_S || age < -CLOCK_SKEW_S)
    ) {
      return json({ error: 'reauth_required' }, 403)
    }
    // Photos first: once the user is gone, their token no longer works for
    // another try, and the files would stay public.
    try {
      await avatars.removeFolder(caller.id.toLowerCase())
    } catch (error) {
      console.error('delete-account: photos not deleted:', String(error))
      return json({ error: 'delete_failed' }, 502)
    }
    try {
      await admin.deleteUser(caller.id)
    } catch (error) {
      console.error('delete-account: user not deleted:', String(error))
      return json({ error: 'delete_failed' }, 502)
    }
    // Once the user is gone, so a failed delete keeps a working Apple
    // sign-in. Best effort, as TN3194 says.
    if (grant && apple) {
      try {
        await apple.revoke(grant)
      } catch (error) {
        console.error(
          'delete-account: Apple token not revoked:',
          String(error),
        )
      }
    }
    // Once more, for an upload that landed in between. The storage policy
    // takes none once the profile is gone.
    try {
      await avatars.removeFolder(caller.id.toLowerCase())
    } catch (error) {
      console.error('delete-account: last photos not deleted:', String(error))
    }
    return json({ deleted: true })
  }
}
