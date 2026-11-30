// The Supabase side of delete-account, over plain HTTP: the Auth API checks
// the caller's token, the Storage API removes the photos and the Auth admin
// API deletes the user, both with the secret key.

import { jwtClaims } from '../_shared/jwt.ts'
import { timedFetch } from '../_shared/timed_fetch.ts'
import type { Admin, Auth, Avatars, Caller } from './handler.ts'

export interface SupabaseConfig {
  url: string
  /** The publishable (anon) key. */
  apiKey: string
  /** The secret (service role) key. Never sent to an app. */
  serviceKey: string
  fetch?: typeof fetch
}

/** The sign-ins the app makes: an email code (`otp`) and a Google or
 *  Apple id token (`oauth`). Others are left out: with a stolen token alone
 *  one can set a password or add an MFA factor, and signing in with those
 *  adds a fresh `password` or `totp` entry. */
const SIGN_IN_METHODS = new Set(['otp', 'oauth'])

/** The latest `amr` timestamp of [claims] for [SIGN_IN_METHODS]: when the
 *  session last signed in the app's way. */
export function signedInAt(claims: Record<string, unknown>): number | null {
  const amr = claims.amr
  if (!Array.isArray(amr)) return null
  let latest: number | null = null
  for (const entry of amr) {
    const { method, timestamp } = (entry ?? {}) as {
      method?: unknown
      timestamp?: unknown
    }
    if (
      typeof method === 'string' && SIGN_IN_METHODS.has(method) &&
      typeof timestamp === 'number' && Number.isFinite(timestamp) &&
      (latest === null || timestamp > latest)
    ) {
      latest = timestamp
    }
  }
  return latest
}

/** The Apple user ids (`sub`) among a user's [identities], as the Auth API
 *  sends them: `id` (the provider's id) and `identity_data.sub`, not
 *  `identity_id`. A fresh code for one of them stands in for a sign-in,
 *  which holds while manual identity linking stays off
 *  (`enable_manual_linking`): with it on, a stolen token could link the
 *  thief's Apple ID. */
export function appleIds(identities: unknown): string[] {
  if (!Array.isArray(identities)) return []
  const ids = new Set<string>()
  for (const identity of identities) {
    if (identity?.provider !== 'apple') continue
    for (const id of [identity.id, identity.identity_data?.sub]) {
      if (typeof id === 'string' && id.length > 0) ids.add(id)
    }
  }
  return [...ids]
}

/** Files one list call returns; a user keeps one photo, so one is enough. */
const LIST_LIMIT = 100
/** List and delete rounds before giving up. */
const MAX_ROUNDS = 10

export function createSupabase(config: SupabaseConfig): {
  auth: Auth
  avatars: Avatars
  admin: Admin
} {
  const doFetch = timedFetch(config.fetch)
  const base = config.url.replace(/\/+$/, '')
  const admin = {
    apikey: config.serviceKey,
    Authorization: `Bearer ${config.serviceKey}`,
  }

  return {
    auth: {
      async caller(token: string): Promise<Caller | null> {
        // The Auth server checks the signature, the expiry and that the
        // session was not signed out.
        const res = await doFetch(`${base}/auth/v1/user`, {
          headers: { apikey: config.apiKey, Authorization: `Bearer ${token}` },
        })
        if (!res.ok) {
          await res.body?.cancel()
          // A bad or old token. Anything else (an outage) is not the
          // caller's fault, so it is not a 401.
          if ([401, 403, 404].includes(res.status)) return null
          throw new Error(`token check failed: ${res.status}`)
        }
        const user = await res.json().catch(() => null)
        const claims = jwtClaims(token)
        if (
          typeof user?.id !== 'string' || !claims || claims.sub !== user.id
        ) {
          return null
        }
        return {
          id: user.id,
          signedInAt: signedInAt(claims),
          appleIds: appleIds(user.identities),
        }
      },
    },

    avatars: {
      async removeFolder(userId: string): Promise<void> {
        for (let round = 0; round < MAX_ROUNDS; round++) {
          const list = await doFetch(
            `${base}/storage/v1/object/list/avatars`,
            {
              method: 'POST',
              headers: { ...admin, 'Content-Type': 'application/json' },
              // The folder, as storage-js `list(path)` sends it.
              body: JSON.stringify({ prefix: userId, limit: LIST_LIMIT }),
            },
          )
          if (!list.ok) {
            await list.body?.cancel()
            throw new Error(`listing the photos failed: ${list.status}`)
          }
          const files = await list.json() as { name?: unknown }[]
          const names = files
            .map((file) => file?.name)
            .filter((name): name is string =>
              typeof name === 'string' && name.length > 0
            )
          if (names.length === 0) return
          const res = await doFetch(`${base}/storage/v1/object/avatars`, {
            method: 'DELETE',
            headers: { ...admin, 'Content-Type': 'application/json' },
            body: JSON.stringify({
              prefixes: names.map((name) => `${userId}/${name}`),
            }),
          })
          await res.body?.cancel()
          if (!res.ok) {
            throw new Error(`deleting the photos failed: ${res.status}`)
          }
        }
        throw new Error('too many photos to delete')
      },
    },

    admin: {
      async deleteUser(userId: string): Promise<void> {
        const res = await doFetch(
          `${base}/auth/v1/admin/users/${encodeURIComponent(userId)}`,
          { method: 'DELETE', headers: admin },
        )
        await res.body?.cancel()
        if (!res.ok && res.status !== 404) {
          throw new Error(`deleting the user failed: ${res.status}`)
        }
      },
    },
  }
}
