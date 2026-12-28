import { V2NIMFriend, V2NIMUser, V2NIMTeam } from '@nimsdk/base'
import { osDisplayName, osJoinedTeams } from '@nimkit-overseas/chat_core_os'

export function conversationFriendName(friend: V2NIMFriend, users: V2NIMUser[]): string {
  return osDisplayName(friend.accountId, users.find((user: V2NIMUser) => user.accountId === friend.accountId), friend)
}

export function conversationSearchFriends(friends: V2NIMFriend[], users: V2NIMUser[], query: string): V2NIMFriend[] {
  const term = query.trim().toLocaleLowerCase()
  if (!term) { return [] }
  return friends.filter((friend: V2NIMFriend) =>
    conversationFriendName(friend, users).toLocaleLowerCase().includes(term) ||
    friend.accountId.toLocaleLowerCase().includes(term))
}

export function conversationSearchTeams(teams: V2NIMTeam[], query: string, discussion: boolean): V2NIMTeam[] {
  const term = query.trim().toLocaleLowerCase()
  if (!term) { return [] }
  return osJoinedTeams(teams, discussion, term)
}

export interface ConversationHighlightPart {
  text: string
  highlighted: boolean
}

export function conversationHighlight(value: string, query: string): ConversationHighlightPart[] {
  const term = query.trim().toLocaleLowerCase()
  if (!term) { return [{ text: value, highlighted: false }] }
  const result: ConversationHighlightPart[] = []
  const text = value.toLocaleLowerCase()
  let offset = 0
  let match = text.indexOf(term)
  while (match >= 0) {
    if (match > offset) { result.push({ text: value.substring(offset, match), highlighted: false }) }
    result.push({ text: value.substring(match, match + term.length), highlighted: true })
    offset = match + term.length
    match = text.indexOf(term, offset)
  }
  if (offset < value.length) { result.push({ text: value.substring(offset), highlighted: false }) }
  return result
}

/** 选中搜索结果后记录关键词，去重前移，最多保留10条。 */
export function conversationRemember(terms: string[], value: string): string[] {
  const term = value.trim()
  if (!term) { return terms }
  return [term].concat(terms.filter((item: string) => item.toLocaleLowerCase() !== term.toLocaleLowerCase())).slice(0, 10)
}
