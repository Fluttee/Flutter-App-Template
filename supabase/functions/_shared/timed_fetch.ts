// Outbound calls that give up: a hung S3 or Supabase call would otherwise
// hold the function until the platform's limit, and the app's own retry
// waits that long too.

/** How long an outbound call may take, its body read included. */
export const OUTBOUND_TIMEOUT_MS = 10_000

/** [doFetch] that aborts a call not done within [ms] (a `TimeoutError`),
 *  whether its answer has not started or its body stalls. A signal the
 *  caller passes still aborts it too. */
export function timedFetch(
  doFetch: typeof fetch = fetch,
  ms = OUTBOUND_TIMEOUT_MS,
): typeof fetch {
  return (input, init) => {
    const timeout = AbortSignal.timeout(ms)
    const own = init?.signal ?? (input instanceof Request ? input.signal : null)
    return doFetch(input, {
      ...init,
      signal: own ? AbortSignal.any([own, timeout]) : timeout,
    })
  }
}
