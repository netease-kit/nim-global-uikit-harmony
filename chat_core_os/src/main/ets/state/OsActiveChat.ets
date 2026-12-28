/** 跨模块仅共享当前可见会话ID；不持有SDK Service或业务实体。 */
@ObservedV2
export class OsActiveChat {
  private static instance?: OsActiveChat
  static get shared(): OsActiveChat { if (!OsActiveChat.instance) { OsActiveChat.instance = new OsActiveChat() }; return OsActiveChat.instance }
  @Trace conversationId: string = ''
  show(id: string): void { this.conversationId = id }
  hide(id: string): void { if (this.conversationId === id) { this.conversationId = '' } }
}
