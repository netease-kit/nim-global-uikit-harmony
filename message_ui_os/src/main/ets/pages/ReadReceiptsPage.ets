import { osDisplayName, osDisplayAvatar, osAvatarName } from '@nimkit-overseas/chat_core_os'
import { MessagePageHeader } from '../view/MessagePageHeader'
import { V2NIMUser } from '@nimsdk/base'
import { OsAvatar, OsEmpty, OsUiState, ChatRouteParams } from '@nimkit-overseas/chat_core_os'
import { MessageState } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'
import { MessageModel } from '../model/MessageModel'

@Builder
export function ReadReceiptsPageBuilder() { ReadReceiptsPage() }
@ComponentV2
export struct ReadReceiptsPage {
  @Local session: ChatSession = new ChatSession('')
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local readTab: boolean = false
  @Local model?: MessageModel
  private stack: NavPathStack = new NavPathStack()
  private accounts(): string[] {
    return (this.readTab ? this.session.receiptDetail?.readAccountList : this.session.receiptDetail?.unreadAccountList) ?? []
  }
  private user(accountId: string): V2NIMUser | undefined {
    return this.session.receiptUsers.find((item: V2NIMUser): boolean => item.accountId === accountId)
  }
  private displayName(accountId: string): string {
    return osDisplayName(accountId, this.user(accountId), this.state.friends.find(friend => friend.accountId === accountId),
      this.session.receiptMembers.find(member => member.accountId === accountId), accountId === this.state.accountId)
  }
  private avatar(accountId: string): string { return osDisplayAvatar(this.user(accountId), this.state.friends.find(friend => friend.accountId === accountId)) }
  private avatarName(accountId: string): string { return osAvatarName(accountId, this.user(accountId), this.state.friends.find(friend => friend.accountId === accountId)) }
  @Builder
  private tab(read: boolean) {
    Column({ space: 6 }) {
      Text(this.session.receiptDetail && !this.session.receiptLoading && !this.session.receiptFailed ?
        (read ? $r('app.string.os_msg_read_count', this.session.receiptDetail.readReceipt.readCount.toString()) :
          $r('app.string.os_msg_unread_count', this.session.receiptDetail.readReceipt.unreadCount.toString())) :
        (read ? $r('app.string.os_read') : $r('app.string.os_unread')))
        .fontSize(15).fontWeight(this.readTab === read ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.readTab === read ? $r('app.color.os_text_primary') : $r('app.color.os_text_secondary')).maxLines(1)
      Row().width('100%').height(2)
        .backgroundColor(this.readTab === read ? $r('app.color.os_text_primary') : Color.Transparent)
    }.layoutWeight(1).height(44).justifyContent(FlexAlign.End).onClick(() => { this.readTab = read })
  }
  build() {
    NavDestination() {
      RelativeContainer() {
        List({ space: 0 }) {
          ListItem() {
            Column() {
              Row({ space: 0 }) { this.tab(false); this.tab(true) }.direction(this.ui.direction).width('100%')
              Row().width('100%').height(1).backgroundColor($r('app.color.os_border'))
            }.width('100%')
          }
          if (this.session.receiptLoading || this.session.receiptFailed || !this.session.receiptDetail || this.accounts().length === 0) {
            ListItem() {
              OsEmpty({ title: this.session.receiptFailed ? $r('app.string.os_load_failed') :
                !this.session.receiptDetail ? $r('app.string.os_msg_receipts_unavailable') : this.readTab ? $r('app.string.os_msg_none_read') : $r('app.string.os_msg_none_unread'),
                loading: this.session.receiptLoading, retry: this.session.receiptFailed,
                onRetry: () => { if (this.model) { this.state.readReceipts(this.session, this.model) } } }).height(260)
            }
          } else {
            ForEach(this.accounts(), (accountId: string) => {
              ListItem() {
                Row({ space: 12 }) {
                  OsAvatar({ accountId: accountId, name: this.avatarName(accountId),
                    avatar: this.avatar(accountId), avatarSize: 40 })
                  Text(this.displayName(accountId)).direction(this.ui.direction).textAlign(TextAlign.Start).fontSize(15).fontColor($r('app.color.os_text_primary'))
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                }.direction(this.ui.direction).width('100%').padding({ left: 8, right: 8, top: 12, bottom: 12 })
              }
            }, (accountId: string): string => accountId)
          }
        }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ left: 14, right: 14 }).contentStartOffset(72).contentEndOffset(20).scrollBar(BarState.Off)
        Column() { MessagePageHeader({ title: $r('app.string.os_msg_read_receipts'), material: false, onBack: () => this.stack.pop() }) }.id('message-page-navigation').width('100%').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      const params = context.pathInfo.param as ChatRouteParams
      this.session = this.state.session(params?.conversationId ?? '')
      this.model = this.session.find(params?.messageClientId ?? '')
      this.session.receiptDetail = undefined
      if (this.model) { this.state.readReceipts(this.session, this.model) }
    })
  }
}
