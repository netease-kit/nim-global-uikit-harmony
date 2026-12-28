import { OsEmoji, OsEmojiCatalog, formatCalendarDate, formatConversationTime } from '@nimkit-overseas/chat_core_os'
export class MessageTextPart {
  text: string
  emoji?: OsEmoji
  link: boolean = false
  mention: boolean = false
  constructor(text: string) { this.text = text }
}
interface DisplayMentionSegment { start: number; end: number; broken?: boolean }
interface DisplayMentionBlock { text: string; segments: DisplayMentionSegment[] }
interface DisplayMentionEnvelope { yxAitMsg?: Record<string, DisplayMentionBlock> }
class DisplayMention {
  start: number
  end: number
  constructor(start: number, end: number) { this.start = start; this.end = end }
}

/** 只读旧yxAitMsg区间，沿国内getAitNodes校验原文和inclusive/exclusive end，不把普通@串当成员。 */
function displayMentions(text: string, extension?: string): DisplayMention[] {
  const result: DisplayMention[] = []
  if (!extension) { return result }
  try {
    const value = JSON.parse(extension) as DisplayMentionEnvelope
    const blocks = value?.yxAitMsg
    if (!blocks || typeof blocks !== 'object' || Array.isArray(blocks)) { return result }
    Object.keys(blocks).forEach((key: string): void => {
      const block = blocks[key]
      if (!block || typeof block.text !== 'string' || !block.text.trim() || !Array.isArray(block.segments)) { return }
      block.segments.forEach((segment: DisplayMentionSegment): void => {
        if (!segment || segment.broken || !Number.isInteger(segment.start) || !Number.isInteger(segment.end) ||
          segment.start < 0 || segment.end <= segment.start || segment.end > text.length) { return }
        let end = Math.min(text.length, segment.end + 1)
        if (text.slice(segment.start, end).trim() !== block.text.trim()) { end = segment.end }
        if (text.slice(segment.start, end).trim() === block.text.trim()) {
          result.push(new DisplayMention(segment.start, end))
        }
      })
    })
  } catch (_) { return result }
  return result.sort((first: DisplayMention, second: DisplayMention): number => first.start - second.start || first.end - second.end)
}

function ordinaryTextParts(text: string): MessageTextPart[] {
  const result: MessageTextPart[] = []
  const tokens = OsEmojiCatalog.tokens()
  let index = 0
  let plainStart = 0
  while (index < text.length) {
    const link = text.startsWith('http://', index) || text.startsWith('https://', index)
    if (link) {
      if (index > plainStart) { result.push(new MessageTextPart(text.slice(plainStart, index))) }
      let end = index
      while (end < text.length && !/\s/.test(text[end])) { end++ }
      const part = new MessageTextPart(text.slice(index, end))
      part.link = true; result.push(part)
      index = end; plainStart = end; continue
    }
    const token = tokens.find((item: string): boolean => text.startsWith(item, index))
    if (token) {
      if (index > plainStart) { result.push(new MessageTextPart(text.slice(plainStart, index))) }
      const part = new MessageTextPart(token)
      part.emoji = OsEmojiCatalog.fromToken(token); result.push(part)
      index += token.length; plainStart = index; continue
    }
    index++
  }
  if (plainStart < text.length) { result.push(new MessageTextPart(text.slice(plainStart))) }
  return result
}

/** 自有tag与URL沿原显示规则；协议mention保持含空格姓名的完整片段，原文不改写。 */
export function messageTextParts(text: string, extension?: string): MessageTextPart[] {
  const result: MessageTextPart[] = []
  let cursor = 0
  displayMentions(text, extension).forEach((mention: DisplayMention): void => {
    if (mention.start < cursor) { return }
    result.push(...ordinaryTextParts(text.slice(cursor, mention.start)))
    const part = new MessageTextPart(text.slice(mention.start, mention.end))
    part.mention = true
    result.push(part)
    cursor = mention.end
  })
  result.push(...ordinaryTextParts(text.slice(cursor)))
  return result
}
export function messageTime(timestamp: number): string {
  const date = new Date(timestamp)
  return `${date.getHours().toString().padStart(2, '0')}:${date.getMinutes().toString().padStart(2, '0')}`
}
export function messageDate(timestamp: number, language: string = 'zh-CN', compact: boolean = true): string {
  return language === 'zh-CN' || !compact ? formatCalendarDate(timestamp, language, Date.now(), true) :
    formatConversationTime(timestamp, Date.now(), language)
}
export function fileSize(bytes: number): string {
  if (bytes < 1024) { return `${bytes} B` }
  if (bytes < 1048576) { return `${(bytes / 1024).toFixed(1)} KB` }
  return `${(bytes / 1048576).toFixed(1)} MB`
}
