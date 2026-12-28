import { V2NIMMessage, V2NIMUser, V2NIMMessageType, V2NIMMessageSendingState,
  IM_ELITE_SDK_VERSION_HUMAN } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { MergeAbstract, parseMerge } from './CustomPayload'

interface MergeHeader { version: number; terminal: number; sdk_version: string; message_count: number }
export class EncodedMerge {
  content: string
  depth: number
  abstracts: MergeAbstract[]
  constructor(content: string, depth: number, abstracts: MergeAbstract[]) {
    this.content = content; this.depth = depth; this.abstracts = abstracts
  }
}

export class MergeProtocol {
  static encode(messages: V2NIMMessage[], users: Map<string, V2NIMUser>,
    summary: (message: V2NIMMessage) => string): EncodedMerge {
    if (messages.length > 100) { throw new Error('Merge exceeds 100 messages') }
    const conversationId = messages[0]?.conversationId
    const selected = messages.filter((message: V2NIMMessage) => {
      if (message.conversationId !== conversationId || message.sendingState !==
        V2NIMMessageSendingState.V2NIM_MESSAGE_SENDING_STATE_SUCCEEDED ||
        (message.messageStatus?.errorCode !== undefined && message.messageStatus.errorCode !== 200)) { return false }
      if (![0, 1, 2, 3, 4, 6, 12, 100].includes(message.messageType)) { return false }
      const nested = message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_CUSTOM ? parseMerge(message.attachment?.raw) : undefined
      return nested === undefined || (nested.depth !== undefined && nested.depth < 3)
    }).sort((a: V2NIMMessage, b: V2NIMMessage) => a.createTime - b.createTime)
    if (selected.length === 0) { throw new Error('No eligible merge messages') }
    let depth = 1
    const lines: string[] = []
    const abstracts: MergeAbstract[] = []
    selected.forEach((source: V2NIMMessage, index: number) => {
      const serialized = ChatCore.sdk.messageConverter.messageSerialization(source)
      if (!serialized) { throw new Error('SDK message serialization failed') }
      const message = ChatCore.sdk.messageConverter.messageDeserialization(serialized)
      if (!message) { throw new Error('SDK message deserialization failed') }
      const nested = message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_CUSTOM ? parseMerge(message.attachment?.raw) : undefined
      if (nested) { depth = Math.max(depth, (nested.depth ?? 0) + 1) }
      const user = users.get(source.senderId)
      const name = user?.name || source.senderId
      let extension: Record<string, Object | undefined> = {}
      try { extension = JSON.parse(message.serverExtension || '{}') as Record<string, Object | undefined> } catch (error) {}
      if (!extension || Array.isArray(extension)) { extension = {} }
      extension['yxAitMsg'] = undefined
      extension['yxReplyMsg'] = undefined
      extension['mergedMessageNickKey'] = name
      extension['mergedMessageAvatarKey'] = user?.avatar || ''
      message.serverExtension = JSON.stringify(extension)
      message.threadReply = undefined
      const line = ChatCore.sdk.messageConverter.messageSerialization(message)
      if (!line) { throw new Error('SDK message serialization failed') }
      lines.push(line)
      if (index < 4) { abstracts.push({ senderNick: name, userAccId: source.senderId, content: summary(source) }) }
    })
    const header: MergeHeader = { version: 0, terminal: 3, sdk_version: IM_ELITE_SDK_VERSION_HUMAN,
      message_count: lines.length }
    return new EncodedMerge(JSON.stringify(header) + '\n' + lines.join('\n'), depth, abstracts)
  }

  static decode(content: string): V2NIMMessage[] {
    const lines = content.replace(/\r\n/g, '\n').split('\n')
    while (lines.length > 1 && lines[lines.length - 1] === '') { lines.pop() }
    const header = JSON.parse(lines[0]) as MergeHeader
    if (header.version !== 0 || !Number.isInteger(header.message_count) || header.message_count < 1 ||
      header.message_count > 100 || header.message_count !== lines.length - 1) { throw new Error('Invalid merge message count/header') }
    const messages: V2NIMMessage[] = []
    for (let index = 1; index < lines.length; index++) {
      const message = ChatCore.sdk.messageConverter.messageDeserialization(lines[index])
      if (!message) { throw new Error('Invalid merge message body') }
      messages.push(message)
    }
    return messages
  }
}
