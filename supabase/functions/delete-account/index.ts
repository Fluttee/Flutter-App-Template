// Deletes the caller's account, on Supabase Edge Functions. The logic is in
// handler.ts; this file only wires it for this host.
// Deploy: `supabase functions deploy delete-account` (config.toml turns the
// gateway's JWT check off: the token is checked in supabase.ts).
// With Sign in with Apple, set APPLE_TEAM_ID, APPLE_KEY_ID,
// APPLE_PRIVATE_KEY and APPLE_BUNDLE_ID as function secrets (README).

import { publishableKey, serviceKey } from '../_shared/supabase_keys.ts'
import { appleConfigFromEnv, createApple } from './apple.ts'
import { createDeleteAccount, json } from './handler.ts'
import { createSupabase } from './supabase.ts'

/** Null, logged, when the platform keys are missing. */
function handler(): ((req: Request) => Promise<Response>) | null {
  const url = Deno.env.get('SUPABASE_URL')?.trim()
  const apiKey = publishableKey()
  const secretKey = serviceKey()
  if (!url || !apiKey || !secretKey) {
    console.error(
      'delete-account is not configured: a Supabase key is missing',
    )
    return null
  }
  const apple = appleConfigFromEnv((name) => Deno.env.get(name))
  return createDeleteAccount({
    ...createSupabase({ url, apiKey, serviceKey: secretKey }),
    apple: apple ? createApple(apple) : null,
  })
}

const handle = handler()

Deno.serve(async (req) => {
  if (!handle) return json({ error: 'not_configured' }, 500)
  try {
    return await handle(req)
  } catch (error) {
    console.error('delete-account failed:', String(error))
    return json({ error: 'delete_failed' }, 502)
  }
})
