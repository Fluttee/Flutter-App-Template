// Sends a push to some users' devices, on Supabase Edge Functions. The
// logic is in handler.ts; this file only wires it for this host.
// Secrets (supabase secrets set): SEND_PUSH_SECRET, a random string of 32+
// characters for the callers, and FCM_SERVICE_ACCOUNT, the Firebase service
// account key file's JSON. Neither goes in the app or .env.
// Deploy: `supabase functions deploy send-push` (config.toml turns the
// gateway's JWT check off: callers show the secret instead).

import { serviceKey } from '../_shared/supabase_keys.ts'
import { createFcm, parseServiceAccount } from './fcm.ts'
import { createSendPush, json } from './handler.ts'
import { createTokens } from './supabase.ts'

/** Null, logged, when a secret is missing. */
function handler(): ((req: Request) => Promise<Response>) | null {
  const url = Deno.env.get('SUPABASE_URL')?.trim()
  const secretKey = serviceKey()
  const secret = Deno.env.get('SEND_PUSH_SECRET')?.trim() ?? ''
  const account = parseServiceAccount(Deno.env.get('FCM_SERVICE_ACCOUNT'))
  if (!url || !secretKey || secret.length < 32 || !account) {
    console.error(
      'send-push is not configured: set SEND_PUSH_SECRET (32+ characters) ' +
        'and FCM_SERVICE_ACCOUNT',
    )
    return null
  }
  return createSendPush({
    secret,
    tokens: createTokens({ url, serviceKey: secretKey }),
    fcm: createFcm({ account }),
  })
}

const handle = handler()

Deno.serve(async (req) => {
  if (!handle) return json({ error: 'not_configured' }, 500)
  try {
    return await handle(req)
  } catch (error) {
    console.error('send-push failed:', String(error))
    return json({ error: 'send_failed' }, 502)
  }
})
