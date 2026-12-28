import { LengthMetrics } from '@kit.ArkUI'
import { V2NIMFriend, V2NIMUser } from '@nimsdk/base'
import { OsUiState, osDisplayName } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { MessageState } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'
import { notificationText } from './NotificationText'

/** 无稿状态先沿旧版居中通知；姓名只读取已有SDK资料，不在build里发起请求。 */
@ComponentV2
export struct MessageNotification {
  @Param @Require model: MessageModel
  @Param accountId: string = ''
  @Local ui: OsUiState = OsUiState.shared
  @Local state: MessageState = MessageState.shared
  @Local session: ChatSession = new ChatSession('')

  aboutToAppear(): void { this.session = this.state.session(this.model.message.conversationId) }
  @Monitor('model')
  private conversationChanged(): void { this.session = this.state.session(this.model.message.conversationId) }

  private name(id: string): string {
    const resources = getContext(this).resourceManager
    if (!id) { return resources.getStringByNameSync('os_notice_member') }
    if (id === this.accountId) { return resources.getStringByNameSync('os_notice_you') }
    const sender = id === this.model.message.senderId ? this.model :
      this.session.messages.find((item: MessageModel): boolean => item.message.senderId === id)
    const friend = this.state.friends.find((item: V2NIMFriend): boolean => item.accountId === id)
    const user = sender?.sender ?? this.session.mentionUsers.find((item: V2NIMUser): boolean => item.accountId === id)
    const label = osDisplayName(id, user, friend ?? sender?.senderFriend, sender?.senderMember)
    return this.ui.direction === Direction.Rtl ? `\u2068${label}\u2069` : label
  }

  private content(_revision: number): string {
    const resources = getContext(this).resourceManager
    return notificationText(this.model.message, (id: string): string => this.name(id),
      (key: string, args: string[]): string => resources.getStringByNameSync(key, ...args))
  }

  build() {
    Text(this.content(this.ui.revision)).fontSize(12).lineHeight(18).fontColor($r('app.color.os_text_tertiary'))
      .textAlign(TextAlign.Center).direction(this.ui.direction).width('100%')
      .padding({ start: LengthMetrics.vp(32), end: LengthMetrics.vp(32), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(12) })
  }
}
