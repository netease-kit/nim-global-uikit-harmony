/** UI文本范围，不复制SDK用户资料；发送时据此填旧@协议。 */
export class MentionRange {
  start: number
  end: number
  accountId: string
  text: string
  all: boolean
  constructor(start: number, end: number, accountId: string, text: string, all: boolean = false) {
    this.start = start; this.end = end; this.accountId = accountId; this.text = text; this.all = all
  }
}
export function reconcileMentions(previous: string, next: string, ranges: MentionRange[]): MentionRange[] {
  let start = 0
  while (start < previous.length && start < next.length && previous[start] === next[start]) { start++ }
  let previousEnd = previous.length
  let nextEnd = next.length
  while (previousEnd > start && nextEnd > start && previous[previousEnd - 1] === next[nextEnd - 1]) {
    previousEnd--; nextEnd--
  }
  const delta = next.length - previous.length
  const result: MentionRange[] = []
  ranges.forEach((range: MentionRange): void => {
    let shifted: MentionRange | undefined
    if (range.end <= start) { shifted = new MentionRange(range.start, range.end, range.accountId, range.text, range.all) }
    else if (range.start >= previousEnd) {
      shifted = new MentionRange(range.start + delta, range.end + delta, range.accountId, range.text, range.all)
    }
    if (shifted && next.slice(shifted.start, shifted.end) === shifted.text) { result.push(shifted) }
  })
  return result
}
export function canMentionAll(discussion: boolean, permission: string | undefined, memberRole: number): boolean {
  return discussion || permission === 'all' || memberRole === 1 || memberRole === 2
}
