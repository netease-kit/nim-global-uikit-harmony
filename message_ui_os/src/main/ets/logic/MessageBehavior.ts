export function timelineContains(ids: string[], id: string): boolean { return ids.includes(id) }
export function matchingChatIndex(names: string[], conversationIds: string[], conversationId: string): number {
  for (let index = names.length - 1; index >= 0; index--) {
    if (names[index] === 'OsChat' && conversationIds[index] === conversationId) { return index }
  }
  return -1
}
export function selectedMediaIndex(ids: string[], id: string): number { return ids.indexOf(id) }
export function showMessageTime(timestamp: number, previous?: number): boolean {
  if (previous === undefined) { return true }
  const currentDate = new Date(timestamp)
  const previousDate = new Date(previous)
  return currentDate.getFullYear() !== previousDate.getFullYear() || currentDate.getMonth() !== previousDate.getMonth() ||
    currentDate.getDate() !== previousDate.getDate() || timestamp - previous > 300000
}
export function formatMessageTimestamp(timestamp: number, now: number = Date.now()): string {
  const date = new Date(timestamp)
  const today = new Date(now)
  const time = `${date.getHours().toString().padStart(2, '0')}:${date.getMinutes().toString().padStart(2, '0')}`
  if (date.getFullYear() !== today.getFullYear()) {
    return `${date.getFullYear()}-${date.getMonth() + 1}-${date.getDate()} ${time}`
  }
  if (date.getMonth() !== today.getMonth() || date.getDate() !== today.getDate()) {
    return `${date.getMonth() + 1}-${date.getDate()} ${time}`
  }
  return time
}
export function calendarDate(timestamp: number): string {
  const date = new Date(timestamp)
  return `${date.getFullYear()}-${date.getMonth() + 1}-${date.getDate()}`
}
/** 原生CALL durations以秒计，沿用旧MessageHelper第一条时长。 */
export function formatCallDuration(seconds: number): string {
  const value = Math.max(0, Math.floor(seconds))
  const hours = Math.floor(value / 3600)
  const minutes = Math.floor((value % 3600) / 60).toString().padStart(2, '0')
  const rest = (value % 60).toString().padStart(2, '0')
  return hours > 0 ? `${hours.toString().padStart(2, '0')}:${minutes}:${rest}` : `${minutes}:${rest}`
}
