import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { V2NIMMessage, V2NIMMessageRevokeNotification } from '@nimsdk/base'
import { ChatCore, OsActiveChat } from '@nimkit-overseas/chat_core_os'
import { SdkConversation } from '../model/ConversationUpdates'
import { mentionsAccount } from '../model/MentionLedger'

/** 独立的会话展示状态：只持久化@消息ID；SDK单例提供真实消息和未读回调。 */
@ObservedV2
export class ConversationMentions {
  private static instance?: ConversationMentions
  static get shared(): ConversationMentions { if (!ConversationMentions.instance) { ConversationMentions.instance = new ConversationMentions() }; return ConversationMentions.instance }
  @Trace ids: string[] = []
  private messages: Map<string, Set<string>> = new Map()
  private store?: preferences.Preferences
  private key: string = ''
  private account: string = ''
  private attached: boolean = false
  private local: boolean = false
  attach(context: common.Context): void {
    const account = ChatCore.sdk.loginService.getLoginUser() ?? ''
    if (this.attached && account === this.account && this.local === ChatCore.localConversation) { return }
    this.detach(); if (!account) { return }
    this.account = account; this.local = ChatCore.localConversation
    this.key = JSON.stringify([ChatCore.appKey, account, this.local])
    try {
      this.store = preferences.getPreferencesSync(context, { name: 'novachat_mentions' })
      const saved = JSON.parse(this.store.getSync(this.key, '{}') as string) as Record<string, string[]>
      Object.keys(saved).forEach((id: string): void => {
        if (Array.isArray(saved[id])) { this.messages.set(id, new Set(saved[id].filter((value: string): boolean => typeof value === 'string' && value.length > 0))) }
      })
    } catch (_) { this.messages.clear() }
    this.publish(false); this.attached = true
    ChatCore.sdk.messageService?.on('onReceiveMessages', this.receive)
    ChatCore.sdk.messageService?.on('onMessageRevokeNotifications', this.revoke)
    if (this.local) { ChatCore.sdk.localConversationService?.on('onConversationChanged', this.changed); ChatCore.sdk.localConversationService?.on('onConversationDeleted', this.deleted) }
    else { ChatCore.sdk.conversationService?.on('onConversationChanged', this.changed); ChatCore.sdk.conversationService?.on('onConversationDeleted', this.deleted) }
  }
  detach(): void {
    if (this.attached) {
      ChatCore.sdk.messageService?.off('onReceiveMessages', this.receive)
      ChatCore.sdk.messageService?.off('onMessageRevokeNotifications', this.revoke)
      if (this.local) { ChatCore.sdk.localConversationService?.off('onConversationChanged', this.changed); ChatCore.sdk.localConversationService?.off('onConversationDeleted', this.deleted) }
      else { ChatCore.sdk.conversationService?.off('onConversationChanged', this.changed); ChatCore.sdk.conversationService?.off('onConversationDeleted', this.deleted) }
    }
    this.attached = false; this.account = ''; this.key = ''; this.store = undefined; this.messages.clear(); this.ids = []
  }
  private current(): boolean { return this.attached && this.account === ChatCore.sdk.loginService.getLoginUser() }
  clear(id: string): void { if (this.messages.delete(id)) { this.publish() } }
  reconcile(items: SdkConversation[]): void { this.changed(items) }
  private changed = (items: SdkConversation[]): void => {
    if (!this.current()) { return }
    let dirty = false
    items.forEach((item: SdkConversation): void => { if (item.unreadCount === 0 && this.messages.delete(item.conversationId)) { dirty = true } })
    if (dirty) { this.publish() }
  }
  private deleted = (ids: string[]): void => { ids.forEach((id: string): void => this.clear(id)) }
  private receive = (items: V2NIMMessage[]): void => {
    if (!this.current()) { return }
    let dirty = false
    items.forEach((message: V2NIMMessage): void => {
      if (message.isSelf || (message.conversationType !== 2 && message.conversationType !== 3) ||
        message.conversationId === OsActiveChat.shared.conversationId || !mentionsAccount(message.serverExtension, this.account)) { return }
      const ids = this.messages.get(message.conversationId) ?? new Set<string>()
      if (!ids.has(message.messageClientId)) { ids.add(message.messageClientId); this.messages.set(message.conversationId, ids); dirty = true }
    })
    if (dirty) { this.publish() }
  }
  private revoke = (items: V2NIMMessageRevokeNotification[]): void => {
    if (!this.current()) { return }
    let dirty = false
    items.forEach((item: V2NIMMessageRevokeNotification): void => {
      const ref = item.messageRefer, ids = this.messages.get(ref.conversationId)
      if (ids?.delete(ref.messageClientId)) { dirty = true; if (ids.size === 0) { this.messages.delete(ref.conversationId) } }
    })
    if (dirty) { this.publish() }
  }
  private publish(save: boolean = true): void {
    this.ids = Array.from(this.messages.keys()).filter((id: string): boolean => (this.messages.get(id)?.size ?? 0) > 0)
    if (!save || !this.key) { return }
    const data: Record<string, string[]> = {}
    this.messages.forEach((ids: Set<string>, id: string): void => { data[id] = Array.from(ids) })
    try { this.store?.putSync(this.key, JSON.stringify(data)); this.store?.flush().catch(() => {}) } catch (_) {}
  }
}
