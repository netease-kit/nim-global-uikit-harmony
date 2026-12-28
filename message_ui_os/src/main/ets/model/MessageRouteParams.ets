import { ChatRouteParams } from '@nimkit-overseas/chat_core_os'
/** 跨模块只传稳定ID，与联系人模块共享结构，不依赖其页面实现。 */
export class MessageContactParams {
  accountId: string = ''
  teamId: string = ''
  conversationId: string = ''
}

/** 内嵌101附件返回聊天时定位外层消息；仅携带稳定ID。 */
export class MessageContentParams extends ChatRouteParams {
  sourceMessageClientId: string
  constructor(conversationId: string, messageClientId: string, sourceMessageClientId: string = '') {
    super(conversationId, messageClientId)
    this.sourceMessageClientId = sourceMessageClientId
  }
}
