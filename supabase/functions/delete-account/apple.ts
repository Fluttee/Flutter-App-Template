// Sign in with Apple's REST API, to revoke the user's Apple tokens when the
// account is deleted (App Store guideline 5.1.1(v), TN3194). Supabase keeps
// no Apple token, so the app sends a fresh authorization code from Apple's
// sheet: this trades it for tokens, says whose they are, and revokes them.

import { base64url, jwtClaims, pemBytes } from '../_shared/jwt.ts'
import { timedFetch } from '../_shared/timed_fetch.ts'
import type { Apple, AppleGrant } from './handler.ts'

export interface AppleConfig {
  /** APPLE_TEAM_ID. */
  teamId: string
  /** APPLE_KEY_ID: the Sign in with Apple key's id. */
  keyId: string
  /** APPLE_PRIVATE_KEY: that key's .p8 file (PEM). */
  privateKey: string
  /** APPLE_BUNDLE_ID: the client id of a code from the iOS sheet. */
  clientId: string
  fetch?: typeof fetch
  /** Milliseconds since the epoch; [Date.now] unless given (tests). */
  now?: () => number
}

const APPLE = 'https://appleid.apple.com'

/** How long a client secret lives. Apple allows up to 6 months; one call
 *  needs a few minutes. */
const SECRET_TTL_S = 5 * 60

/** The Apple config from the function's secrets, or null when one is
 *  missing. */
export function appleConfigFromEnv(
  env: (name: string) => string | undefined,
): AppleConfig | null {
  const teamId = env('APPLE_TEAM_ID')?.trim()
  const keyId = env('APPLE_KEY_ID')?.trim()
  const privateKey = env('APPLE_PRIVATE_KEY')?.trim()
  const clientId = env('APPLE_BUNDLE_ID')?.trim()
  if (!teamId || !keyId || !privateKey || !clientId) return null
  return { teamId, keyId, privateKey, clientId }
}

export function createApple(config: AppleConfig): Apple & {
  /** The client secret a call sends; for tests. */
  clientSecret(): Promise<string>
} {
  const doFetch = timedFetch(config.fetch)
  const now = config.now ?? Date.now
  let key: Promise<CryptoKey> | null = null

  /** An ES256 JWT from the key, as "Creating a client secret" says. */
  async function clientSecret(): Promise<string> {
    // A key that does not load is tried again on the next call.
    key ??= Promise.resolve()
      .then(() =>
        crypto.subtle.importKey(
          'pkcs8',
          pemBytes(config.privateKey),
          { name: 'ECDSA', namedCurve: 'P-256' },
          false,
          ['sign'],
        )
      )
      .catch((error) => {
        key = null
        throw error
      })
    const iat = Math.floor(now() / 1000)
    const unsigned = `${
      base64url(JSON.stringify({ alg: 'ES256', kid: config.keyId }))
    }.${
      base64url(JSON.stringify({
        iss: config.teamId,
        iat,
        exp: iat + SECRET_TTL_S,
        aud: APPLE,
        sub: config.clientId,
      }))
    }`
    // WebCrypto gives the raw r || s signature a JWT wants.
    const signature = await crypto.subtle.sign(
      { name: 'ECDSA', hash: 'SHA-256' },
      await key,
      new TextEncoder().encode(unsigned),
    )
    return `${unsigned}.${base64url(new Uint8Array(signature))}`
  }

  async function post(path: string, form: Record<string, string>) {
    return doFetch(`${APPLE}${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        client_id: config.clientId,
        client_secret: await clientSecret(),
        ...form,
      }),
    })
  }

  return {
    clientSecret,

    async exchange(code: string): Promise<AppleGrant | null> {
      const noGrant = (why: string) => {
        console.error(`delete-account: no Apple token: ${why}`)
        return null
      }
      try {
        await clientSecret()
      } catch (error) {
        return noGrant(`the key does not load: ${error}`)
      }
      const res = await post('/auth/token', {
        code,
        grant_type: 'authorization_code',
      })
      const body = await res.json().catch(() => null)
      // Apple down or busy: worth another try.
      if (res.status >= 500 || res.status === 429) {
        throw new Error(`Apple answered ${res.status}`)
      }
      if (!res.ok) {
        // invalid_grant: a used or expired code (single use, valid five
        // minutes), or one for another client id. invalid_client: the key,
        // key id, team or bundle id is wrong. None gets better on a retry.
        return noGrant(`${res.status} ${body?.error}`)
      }
      // Straight from Apple over TLS, so the claims are read, not verified.
      const claims = jwtClaims(String(body?.id_token ?? ''))
      const aud = claims?.aud
      if (
        claims?.iss !== APPLE ||
        !(aud === config.clientId ||
          (Array.isArray(aud) && aud.includes(config.clientId))) ||
        typeof claims.sub !== 'string' || claims.sub.length === 0
      ) {
        return noGrant('an unexpected id token')
      }
      const refresh = body?.refresh_token
      const access = body?.access_token
      if (typeof refresh === 'string' && refresh.length > 0) {
        return { sub: claims.sub, token: refresh, tokenType: 'refresh_token' }
      }
      if (typeof access === 'string' && access.length > 0) {
        return { sub: claims.sub, token: access, tokenType: 'access_token' }
      }
      return noGrant('no token in the answer')
    },

    async revoke(grant: AppleGrant): Promise<void> {
      const res = await post('/auth/revoke', {
        token: grant.token,
        token_type_hint: grant.tokenType,
      })
      await res.body?.cancel()
      if (!res.ok) throw new Error(`Apple revoke failed: ${res.status}`)
    },
  }
}
