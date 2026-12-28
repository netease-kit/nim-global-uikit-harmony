import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { V2NIMMessagePinNotification, V2NIMMessagePinState } from '@nimsdk/base'

/** 名片只保存Pin消息ID的计数投影，直接读取SDK，不持有Service或复制消息。 */
@ObservedV2
export class ProfilePinCount {
  @Trace count: number | undefined = undefined
  private conversationId: string = ''
  private account: string = ''
  private generation: number = 0
  private ids: Set<string> = new Set()
  private changes: Map<string, boolean> = new Map()
  private listening: boolean = false
  show(id: string): void {
    if (this.listening && id === this.conversationId && this.account === ChatCore.sdk.loginService.getLoginUser()) { return }
    this.hide(); this.conversationId = id; this.account = ChatCore.sdk.loginService.getLoginUser() ?? ''
    if (!id || !this.account) { return }
    this.listening = true
    ChatCore.sdk.messageService?.on('onMessagePinNotification', this.changed)
    this.refresh()
  }
  hide(): void {
    if (this.listening) { ChatCore.sdk.messageService?.off('onMessagePinNotification', this.changed) }
    this.generation++; this.listening = false; this.count = undefined; this.ids.clear(); this.changes.clear()
  }
  private current(token: number): boolean {
    return this.listening && token === this.generation && this.account === ChatCore.sdk.loginService.getLoginUser()
  }
  private async refresh(): Promise<void> {
    const token = this.generation
    try {
      const pins = await ChatCore.sdk.messageService?.getPinnedMessageList(this.conversationId)
      if (!this.current(token) || !pins) { return }
      const ids = new Set<string>(pins.filter(pin => pin.messageRefer.conversationId === this.conversationId)
        .map(pin => pin.messageRefer.messageClientId))
      this.changes.forEach((add: boolean, id: string): void => { if (add) { ids.add(id) } else { ids.delete(id) } })
      this.ids = ids; this.count = ids.size
    } catch (_) { /* 未取得真实列表时留空，不显示伪造零值。 */ }
  }
  private changed = (event: V2NIMMessagePinNotification): void => {
    if (!this.current(this.generation) || event.pin.messageRefer.conversationId !== this.conversationId) { return }
    const id = event.pin.messageRefer.messageClientId, add = event.pinState !== V2NIMMessagePinState.V2NIM_MESSAGE_PIN_STATE_NOT_PINNED
    this.changes.set(id, add)
    if (add) { this.ids.add(id) } else { this.ids.delete(id) }
    if (this.count !== undefined) { this.count = this.ids.size }
  }
}
