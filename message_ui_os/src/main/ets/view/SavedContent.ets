import { MessageModel } from '../model/MessageModel'
import { MessagePlatformHooks, SavedMessage } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'

/** 仅当原生身份实体缺失时，展示既有收藏协议保存的名称；不修改Model或收藏数据。 */
export function savedSenderName(item: SavedMessage): string {
  const model = item.message
  if (!model || !model.message) { return '' }
  const name = model.senderName
  if (model.sender || model.senderFriend || model.senderMember || (name && name !== model.message.senderId)) { return name }
  try {
    const payload = JSON.parse(item.collection.collectionData) as Record<string, string>
    const savedName = payload['senderName']
    if (typeof savedName === 'string' && savedName.trim()) { return savedName }
  } catch (_) {}
  return name
}

/** 收藏内容动作与原消息定位分开；只消费已有原生Model与平台能力。 */
export async function openSavedContent(model: MessageModel, platform: MessagePlatformHooks,
  onMedia: (model: MessageModel) => void, onMerge: (model: MessageModel) => void): Promise<boolean> {
  const type = model.message.messageType
  if (type === 1 || type === 3) { onMedia(model); return true }
  if (type === 2 && platform.playAudio) { await platform.playAudio(model); return true }
  if (type === 6 && platform.openFile) { await platform.openFile(model); return true }
  if (type === 4 && platform.openLocation) { await platform.openLocation(model); return true }
  if (model.merge) { onMerge(model); return true }
  return false
}

function nestedSavedContent(models: MessageModel[], id: string): MessageModel | undefined {
  for (const model of models) {
    if (model.message.messageClientId === id) { return model }
    const nested = nestedSavedContent(model.mergeMessages, id)
    if (nested) { return nested }
  }
  return undefined
}

/** 原会话已删除消息时，收藏保留的SDK Model仍可预览；不写入会话列表或制造历史记录。 */
export function resolveSavedContent(session: ChatSession, saved: SavedMessage[], id: string): MessageModel | undefined {
  const existing = session.find(id)
  if (existing) { return existing }
  const models = saved.filter((item: SavedMessage): boolean =>
    item.message?.message.conversationId === session.conversationId)
    .map((item: SavedMessage): MessageModel => item.message!)
  return nestedSavedContent(models, id)
}
