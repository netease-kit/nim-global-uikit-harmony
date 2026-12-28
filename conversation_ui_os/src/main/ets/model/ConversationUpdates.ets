import { V2NIMConversation, V2NIMLocalConversation } from '@nimsdk/base'
export type SdkConversation = V2NIMConversation | V2NIMLocalConversation

/** 合并直接保存SDK对象引用，不复制实体字段。 */
export function mergeConversations(current: SdkConversation[], incoming: SdkConversation[]): SdkConversation[] {
  const map: Map<string, SdkConversation> = new Map()
  current.forEach((item: SdkConversation) => map.set(item.conversationId, item))
  incoming.forEach((item: SdkConversation) => map.set(item.conversationId, item))
  return Array.from(map.values()).sort((a: SdkConversation, b: SdkConversation) => b.sortOrder - a.sortOrder)
}
export function removeConversations(current: SdkConversation[], ids: string[]): SdkConversation[] {
  const removed: Set<string> = new Set(ids)
  return current.filter((item: SdkConversation) => !removed.has(item.conversationId))
}
