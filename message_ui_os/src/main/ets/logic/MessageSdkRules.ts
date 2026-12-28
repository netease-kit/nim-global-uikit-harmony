/** 请求票据单调递增，clear后重新begin也不会碰撞旧票据。 */
export class RequestEpoch {
  private versions: Map<string, number> = new Map<string, number>()
  private counter: number = 0
  begin(key: string): number { this.counter++; this.versions.set(key, this.counter); return this.counter }
  invalidate(key: string): void { this.begin(key) }
  current(key: string, version: number): boolean { return this.versions.get(key) === version }
  clear(): void { this.versions.clear(); this.counter++ }
}
export interface CommentIdentity { operatorId: string; index: number }
export interface CommentChange<T extends CommentIdentity> { operatorId: string; index: number; add: boolean; comment?: T }
export function mergeCommentQuery<T extends CommentIdentity>(existing: T[], changes: CommentChange<T>[]): T[] {
  const map: Map<string, T> = new Map<string, T>()
  existing.forEach((item: T): void => { map.set(`${item.operatorId}:${item.index}`, item) })
  changes.forEach((change: CommentChange<T>): void => {
    const key = `${change.operatorId}:${change.index}`
    if (change.add && change.comment) { map.set(key, change.comment) } else { map.delete(key) }
  })
  return Array.from(map.values())
}
export function applyCommentChange<T extends CommentIdentity>(existing: T[], change: CommentChange<T>): T[] {
  return mergeCommentQuery(existing, [change])
}
export interface MentionInput { start: number; end: number; accountId: string; text: string; all: boolean }
export interface MentionSegment { start: number; end: number; broken: boolean }
export interface MentionBlock { accountId: string; text: string; segments: MentionSegment[] }
export interface MentionEnvelope { yxAitMsg: Record<string, MentionBlock> }
export function mentionExtension(ranges: MentionInput[]): MentionEnvelope {
  const blocks: Record<string, MentionBlock> = {}
  ranges.forEach((range: MentionInput): void => {
    const key = range.all ? 'ait_all' : range.accountId
    let block = blocks[key]
    if (!block) { block = { accountId: key, text: range.text, segments: [] }; blocks[key] = block }
    block.segments.push({ start: range.start, end: range.end - 1, broken: false })
  })
  const result: MentionEnvelope = { yxAitMsg: blocks }
  return result
}
