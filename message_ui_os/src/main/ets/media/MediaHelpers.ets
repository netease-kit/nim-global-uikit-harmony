/** Pure media decisions shared by platform operations and unit tests. */
export function isRemoteMediaSource(uri: string): boolean {
  return /^https?:\/\//i.test(uri.trim())
}

export function mediaExtension(uri: string, fallback: string): string {
  const safeFallback = /^[a-z0-9]{1,8}$/i.test(fallback) ? fallback.toLowerCase() : 'bin'
  const clean = uri.split(/[?#]/, 1)[0]
  const slash = clean.lastIndexOf('/')
  const name = slash >= 0 ? clean.substring(slash + 1) : clean
  const dot = name.lastIndexOf('.')
  if (dot <= 0 || dot === name.length - 1) { return safeFallback }
  const extension = name.substring(dot + 1).toLowerCase()
  return /^[a-z0-9]{1,8}$/.test(extension) ? extension : safeFallback
}

export function elapsedSeconds(startAt: number, now: number): number {
  if (now <= startAt) { return 0 }
  return Math.floor((now - startAt) / 1000)
}
