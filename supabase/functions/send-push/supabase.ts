// The push_tokens table over the REST API, with the secret key: the table
// has no policies, so only this key reads and deletes its rows.

import { timedFetch } from '../_shared/timed_fetch.ts'
import type { PushToken, Tokens } from './handler.ts'

export interface SupabaseConfig {
  url: string
  /** The secret (service role) key. Never sent to an app. */
  serviceKey: string
  fetch?: typeof fetch
}

export function createTokens(config: SupabaseConfig): Tokens {
  const doFetch = timedFetch(config.fetch)
  const table = `${config.url.replace(/\/+$/, '')}/rest/v1/push_tokens`
  const headers = {
    apikey: config.serviceKey,
    Authorization: `Bearer ${config.serviceKey}`,
  }

  return {
    async forUsers(userIds: string[]): Promise<PushToken[]> {
      // The ids are UUIDs (handler.ts), safe in the filter as they are.
      const query = new URLSearchParams({
        select: 'token,platform,updated_at',
        user_id: `in.(${userIds.join(',')})`,
      })
      const res = await doFetch(`${table}?${query}`, { headers })
      if (!res.ok) {
        await res.body?.cancel()
        throw new Error(`reading the tokens failed: ${res.status}`)
      }
      const rows = await res.json() as {
        token?: unknown
        platform?: unknown
        updated_at?: unknown
      }[]
      return rows.flatMap((row) => {
        const updatedAt = Date.parse(String(row.updated_at))
        return typeof row.token === 'string' &&
            (row.platform === 'android' || row.platform === 'ios') &&
            Number.isFinite(updatedAt)
          ? [{ token: row.token, platform: row.platform, updatedAt }]
          : []
      })
    },

    async remove(token: string): Promise<void> {
      const query = new URLSearchParams({ token: `eq.${token}` })
      const res = await doFetch(`${table}?${query}`, {
        method: 'DELETE',
        headers,
      })
      await res.body?.cancel()
      if (!res.ok) throw new Error(`deleting a token failed: ${res.status}`)
    },
  }
}
