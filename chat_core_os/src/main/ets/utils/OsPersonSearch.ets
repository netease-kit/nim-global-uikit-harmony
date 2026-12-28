import { V2NIMUser, V2NIMFriend, V2NIMTeamMember } from '@nimsdk/base'
import { osDisplayName } from './OsIdentity'

/** 搜索展示投影，仅包含派生文本；SDK实体始终由调用方保留原引用。 */
export class OsPersonSearchResult {
  primaryText: string = ''
  primaryMatched: boolean = false
  secondaryText: string = ''
  matches: boolean = true
}

export function osPersonSearch(accountId: string, query: string, user?: V2NIMUser, friend?: V2NIMFriend,
  member?: V2NIMTeamMember, currentUser: boolean = false): OsPersonSearchResult {
  const result = new OsPersonSearchResult()
  result.primaryText = osDisplayName(accountId, user, friend, member, currentUser)
  const keyword = query.trim().toLowerCase()
  if (!keyword) { return result }
  result.primaryMatched = result.primaryText.toLowerCase().includes(keyword)
  if (result.primaryMatched) { return result }
  const candidates = [currentUser ? '' : friend?.alias ?? '', member?.teamNick ?? '',
    (user ?? friend?.userProfile)?.name ?? '', accountId]
  result.secondaryText = candidates.find(value => value.toLowerCase().includes(keyword)) ?? ''
  result.matches = result.secondaryText.length > 0
  return result
}

export class OsSearchSegments {
  startText: string = ''
  matchedText: string = ''
  endText: string = ''
}

/** 保留原始大小写；长名围绕首次命中截取，不拆UTF16代理对。 */
export function osSearchSegments(text: string, query: string, maxLength: number = 16): OsSearchSegments {
  const result = new OsSearchSegments()
  const keyword = query.trim().toLowerCase()
  const folded = text.toLowerCase()
  const foldedIndex = keyword ? folded.indexOf(keyword) : -1
  if (foldedIndex < 0) { result.startText = text; return result }
  let index = foldedIndex
  let matchEnd = foldedIndex + keyword.length
  if (folded.length !== text.length) {
    // İ等字符的小写会扩展为多个码元，折叠串的位置不能直接用于切原串。
    let foldedOffset = 0
    for (let sourceOffset = 0; sourceOffset < text.length;) {
      const width = /[\uD800-\uDBFF]/.test(text.charAt(sourceOffset)) &&
        /[\uDC00-\uDFFF]/.test(text.charAt(sourceOffset + 1)) ? 2 : 1
      const foldedWidth = text.slice(sourceOffset, sourceOffset + width).toLowerCase().length
      if (foldedIndex >= foldedOffset && foldedIndex < foldedOffset + foldedWidth) { index = sourceOffset }
      if (foldedIndex + keyword.length > foldedOffset && foldedIndex + keyword.length <= foldedOffset + foldedWidth) {
        matchEnd = sourceOffset + width
        break
      }
      foldedOffset += foldedWidth
      sourceOffset += width
    }
  }
  const matchLength = matchEnd - index
  const budget = Math.max(matchLength, maxLength)
  let start = Math.max(0, index - Math.floor((budget - matchLength) / 2))
  let end = Math.min(text.length, start + budget)
  start = Math.max(0, Math.min(start, end - budget))
  if (start > 0 && /[\uDC00-\uDFFF]/.test(text.charAt(start))) { start-- }
  if (end < text.length && /[\uDC00-\uDFFF]/.test(text.charAt(end))) { end++ }
  result.startText = (start > 0 ? '…' : '') + text.slice(start, index)
  result.matchedText = text.slice(index, matchEnd)
  result.endText = text.slice(matchEnd, end) + (end < text.length ? '…' : '')
  return result
}
