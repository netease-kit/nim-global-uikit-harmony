/** 页面间使用稳定标识，不携带SDK实例或Service。 */
export class ChatRouteParams {
  conversationId: string = ''
  messageClientId: string = ''
  constructor(conversationId: string = '', messageClientId: string = '') {
    this.conversationId = conversationId
    this.messageClientId = messageClientId
  }
}
