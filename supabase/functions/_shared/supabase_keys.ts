// The project's API keys, which the platform sets on every function.

/** The `default` key of the JSON list in [name], if any. */
function defaultKey(name: string): string | undefined {
  const keys = Deno.env.get(name)
  if (!keys) return undefined
  try {
    const key = JSON.parse(keys).default
    if (typeof key === 'string') return key
  } catch {
    // Fall back to the legacy key.
  }
  return undefined
}

/** The publishable (anon) key. */
export function publishableKey(): string | undefined {
  return defaultKey('SUPABASE_PUBLISHABLE_KEYS') ??
    Deno.env.get('SUPABASE_ANON_KEY')
}

/** The secret (service role) key. Never sent to an app. */
export function serviceKey(): string | undefined {
  return defaultKey('SUPABASE_SECRET_KEYS') ??
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
}
