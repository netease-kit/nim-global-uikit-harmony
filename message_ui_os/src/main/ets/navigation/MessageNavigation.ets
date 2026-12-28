import { ChatCore, ChatRouteParams, RouteNames } from '@nimkit-overseas/chat_core_os'
import { ChatSession } from '../state/ChatSession'
import { MessageState } from '../state/MessageState'
import { matchingChatIndex } from '../logic/MessageBehavior'

/** 已完成定位的入口统一使用原生栈：复用同会话，替换其他会话，清理旧重复聊天子树。 */
export function openLocatedChat(stack: NavPathStack, conversationId: string, messageClientId: string): void {
  if (!conversationId) { return }
  const names = stack.getAllPathName()
  const ids = names.map((_name: string, index: number): string => {
    const params = stack.getParamByIndex(index) as ChatRouteParams | undefined
    return params?.conversationId ?? ''
  })
  const firstChat = names.indexOf(RouteNames.CHAT)
  if (firstChat < 0) {
    stack.pushPathByName(RouteNames.CHAT, new ChatRouteParams(conversationId, messageClientId))
    return
  }
  const matchingIndex = matchingChatIndex(names, ids, conversationId)
  const target = matchingIndex >= 0 ? matchingIndex : firstChat
  const stale: number[] = []
  for (let index = 0; index < target; index++) {
    if (index >= firstChat || (matchingIndex < 0 &&
      (names[index] === RouteNames.CONTACT_INFO || names[index] === RouteNames.GROUP_PROFILE))) { stale.push(index) }
  }
  stack.popToIndex(target)
  if (matchingIndex < 0) { stack.replacePathByName(RouteNames.CHAT, new ChatRouteParams(conversationId, messageClientId)) }
  if (stale.length > 0) { stack.removeByIndexes(stale) }
}

/** 搜索、共享内容与媒体原文入口：已有同会话先恢复锚点，再执行同一原生导航。 */
export async function navigateToMessage(stack: NavPathStack, session: ChatSession, messageClientId: string): Promise<void> {
  const sourceSdk = ChatCore.sdk
  const sourceAccount = sourceSdk.loginService.getLoginUser()
  const sourceNames = stack.getAllPathName()
  const sourceParams = sourceNames.map((_name: string, index: number): Object | undefined => stack.getParamByIndex(index) as Object | undefined)
  const names = stack.getAllPathName()
  const ids = names.map((_name: string, index: number): string => {
    const params = stack.getParamByIndex(index) as ChatRouteParams | undefined
    return params?.conversationId ?? ''
  })
  if (matchingChatIndex(names, ids, session.conversationId) >= 0) {
    await MessageState.shared.locateMessage(session, messageClientId)
  }
  try {
    if (ChatCore.sdk !== sourceSdk || ChatCore.sdk.loginService.getLoginUser() !== sourceAccount ||
      stack.getAllPathName().length !== sourceNames.length ||
      stack.getAllPathName().some((name: string, index: number): boolean => name !== sourceNames[index] || stack.getParamByIndex(index) !== sourceParams[index])) { return }
  } catch (_) { return }
  openLocatedChat(stack, session.conversationId, messageClientId)
}
