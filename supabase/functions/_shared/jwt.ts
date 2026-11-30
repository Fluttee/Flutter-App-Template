// JWT pieces the functions share: base64url, PEM private keys, and reading
// claims. Signing stays with each caller (RS256 for FCM, ES256 for Apple).

export function base64url(bytes: Uint8Array | string): string {
  const data = typeof bytes === 'string'
    ? new TextEncoder().encode(bytes)
    : bytes
  let text = ''
  for (const byte of data) text += String.fromCharCode(byte)
  return btoa(text).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
}

/** The DER bytes of a PKCS #8 PEM key, for `importKey('pkcs8')`. A key set
 *  as a one-line secret, with literal `\n`, works too. */
export function pemBytes(pem: string): Uint8Array<ArrayBuffer> {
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

/** The claims of [token], without checking it. */
export function jwtClaims(token: string): Record<string, unknown> | null {
  const part = token.split('.')[1]
  if (!part) return null
  try {
    const base64 = part.replace(/-/g, '+').replace(/_/g, '/')
    const padded = base64 + '='.repeat((4 - (base64.length % 4)) % 4)
    const bytes = Uint8Array.from(atob(padded), (c) => c.charCodeAt(0))
    const claims = JSON.parse(new TextDecoder().decode(bytes))
    return typeof claims === 'object' && claims !== null ? claims : null
  } catch {
    return null
  }
}
