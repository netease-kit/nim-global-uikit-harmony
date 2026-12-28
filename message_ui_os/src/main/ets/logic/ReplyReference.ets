import { V2NIMMessage, V2NIMMessageRefer } from '@nimsdk/base'

interface LegacyReply {
  idClient: string
  idServer: string
  from: string
  time: number
  to: string
  receiverId: string
  scene: number
}
interface LegacyReplyExtension { yxReplyMsg?: LegacyReply }

/** 原生 thread 优先；旧版 yxReplyMsg 仅转换为 SDK 查询参数，不复制消息实体。 */
export function replyReference(message: V2NIMMessage): V2NIMMessageRefer | undefined {
  if (message.threadReply) { return message.threadReply }
  try {
    const legacy = (JSON.parse(message.serverExtension || '{}') as LegacyReplyExtension).yxReplyMsg
    if (!legacy || typeof legacy.idClient !== 'string' || !legacy.idClient ||
      typeof legacy.to !== 'string' || !legacy.to || typeof legacy.from !== 'string' ||
      typeof legacy.time !== 'number' || typeof legacy.scene !== 'number') { return undefined }
    return { messageClientId: legacy.idClient, messageServerId: legacy.idServer,
      senderId: legacy.from, createTime: legacy.time, conversationId: legacy.to,
      receiverId: legacy.receiverId, conversationType: legacy.scene }
  } catch (error) { return undefined }
}
