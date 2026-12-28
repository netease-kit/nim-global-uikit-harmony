import { ContactRouteParams } from '../state/ContactState'
import { ChatRouteParams, RouteNames } from '@nimkit-overseas/chat_core_os'

/** 资料页左侧标题表示直接返回的页面；不根据更深层的聊天记录推断。 */
export function profileBackTitle(pathNames: string[]): Resource {
  if (pathNames.length < 2) { return $r('app.string.os_contacts') }
  const parent = pathNames[pathNames.length - 2]
  if (parent === RouteNames.CHAT) { return $r('app.string.os_chat_title') }
  if (parent === RouteNames.MY_GROUPS) { return $r('app.string.os_my_groups') }
  if (parent === RouteNames.GROUP_MEMBERS) { return $r('app.string.os_members') }
  if (parent === RouteNames.ADD_FRIEND) { return $r('app.string.os_search_user') }
  if (parent === RouteNames.SEARCH_GROUP) { return $r('app.string.os_search_group') }
  if (parent === RouteNames.NEW_CONTACTS) { return $r('app.string.os_new_contacts') }
  return $r('app.string.os_back')
}

/** 名片的Message/Open Group只复用当前原生栈；换会话清掉旧聊天的所有子页。 */
export function openProfileChat(stack: NavPathStack, conversationId: string): void {
  if (!conversationId) { return }
  const names = stack.getAllPathName()
  const firstChat = names.indexOf(RouteNames.CHAT)
  if (firstChat < 0) { stack.pushPathByName(RouteNames.CHAT, new ChatRouteParams(conversationId)); return }
  let matchingIndex: number = -1
  names.forEach((name: string, index: number): void => {
    const params = stack.getParamByIndex(index) as ChatRouteParams | undefined
    if (name === RouteNames.CHAT && params?.conversationId === conversationId) { matchingIndex = index }
  })
  const target = matchingIndex >= 0 ? matchingIndex : firstChat
  const stale: number[] = []
  for (let index = 0; index < target; index++) {
    // 旧重复聊天之间的全部子页一起清理；换会话也移除旧聊天之前的名片。
    if (index >= firstChat || (matchingIndex < 0 &&
      (names[index] === RouteNames.CONTACT_INFO || names[index] === RouteNames.GROUP_PROFILE))) { stale.push(index) }
  }
  stack.popToIndex(target)
  if (matchingIndex < 0) { stack.replacePathByName(RouteNames.CHAT, new ChatRouteParams(conversationId)) }
  if (stale.length > 0) { stack.removeByIndexes(stale) }
}

/** 同一原生栈只保留一张联系人/群名片；群设置不属于名片。 */
export function openContactProfile(stack: NavPathStack, route: string, params: ContactRouteParams): void {
  const names = stack.getAllPathName()
  const matches: number[] = []
  const remove: number[] = []
  names.forEach((name: string, index: number): void => {
    if (name !== RouteNames.CONTACT_INFO && name !== RouteNames.GROUP_PROFILE) { return }
    const previous = stack.getParamByIndex(index) as ContactRouteParams | undefined
    const same = name === route && (name === RouteNames.CONTACT_INFO ? previous?.accountId === params.accountId : previous?.teamId === params.teamId)
    if (same) { matches.push(index) } else { remove.push(index) }
  })
  const keep = matches.length > 0 ? matches[matches.length - 1] : -1
  matches.slice(0, -1).forEach((index: number): void => { remove.push(index) })
  if (remove.length > 0) { stack.removeByIndexes(remove) }
  if (keep >= 0) {
    const removedBefore = remove.filter((index: number): boolean => index < keep).length
    stack.moveIndexToTop(keep - removedBefore)
  } else { stack.pushPathByName(route, params) }
}
