import { LengthMetrics } from '@kit.ArkUI'
import { V2NIMMessagePin } from '@nimsdk/base'
import { ChatCore, ChatRouteParams, OsAvatar, OsEmpty, OsGlassButton, OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageState } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'
import { MessagePins } from '../state/MessagePins'
import { MessagePageTasks } from '../view/MessagePageTasks'
import { ChatGlass } from '../view/ChatGlass'
import { openLocatedChat } from '../navigation/MessageNavigation'
import { MessagePinSender, messagePinSender, messagePinDate } from '../logic/MessagePinPresentation'
import { MessagePinPreview } from '../view/MessagePinPreview'

@Builder
export function MessagePinsPageBuilder() { MessagePinsPage() }

/** Pinned 独立列表；消息 Pin 与会话置顶互不关联，沿用原 SDK refer 和定位链路。 */
@ComponentV2
export struct MessagePinsPage {
  @Local session: ChatSession = new ChatSession('')
  @Local pins: MessagePins = new MessagePins()
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local loading: boolean = true
  @Local failed: boolean = false
  @Local locating: boolean = false
  @Local menuPinId: string = ''
  private stack: NavPathStack = new NavPathStack()
  private tasks: MessagePageTasks = new MessagePageTasks()

  private load(): void {
    if (this.locating) { return }
    this.loading = true; this.failed = false
    this.tasks.run(() => this.pins.show(this.session), () => { this.loading = false }, () => {
      this.loading = false; this.failed = true
    })
  }
  private start(): void {
    this.tasks.show(); this.locating = false; this.load()
  }
  private stop(): void { this.menuPinId = ''; this.tasks.hide(); this.pins.hide() }
  private showError(): void {
    this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_action_failed') })
  }
  private unpin(pin: V2NIMMessagePin): void {
    if (this.loading || this.locating || !this.pins.canUnpin(pin)) { return }
    this.tasks.run(async () => {
      if (!await this.pins.unpin(pin)) { throw new Error('Unpin failed') }
    }, () => {}, () => this.showError())
  }
  private locate(pin: V2NIMMessagePin): void {
    if (this.loading || this.locating || !this.pins.modelFor(pin)) { return }
    const account = ChatCore.sdk.loginService.getLoginUser()
    const id = pin.messageRefer.messageClientId
    this.locating = true
    this.tasks.run(() => this.state.locateMessage(this.session, id), () => {
      this.locating = false
      if (ChatCore.sdk.loginService.getLoginUser() !== account) { return }
      if (this.session.anchorId !== id) { this.showError(); return }
      openLocatedChat(this.stack, this.session.conversationId, id)
    }, () => { this.locating = false; this.showError() })
  }

  @Builder private pinCard(pin: V2NIMMessagePin) {
    Column({ space: 12 }) {
      this.senderHeader(pin, messagePinSender(pin, this.pins.modelFor(pin), this.pins.users, this.pins.friends, this.pins.members))
      Divider().strokeWidth(1).color($r('app.color.os_pin_divider'))
      MessagePinPreview({ model: this.pins.modelFor(pin), maxWidth: 330,
        onOpen: () => this.locate(pin), onLink: (url: string) => { this.state.openLink(url) } })
    }.direction(this.ui.direction).alignItems(HorizontalAlign.Start).width('100%')
      .padding({ top: LengthMetrics.vp(13), bottom: LengthMetrics.vp(13), start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
      .borderRadius(20).backgroundColor($r('app.color.os_surface'))
      .bindContextMenu(this.pinMenu(pin), ResponseType.LongPress)
  }

  @Builder private senderHeader(pin: V2NIMMessagePin, sender: MessagePinSender) {
    Row() {
      Row({ space: 8 }) {
        OsAvatar({ accountId: sender.accountId, name: sender.avatarName, avatar: sender.avatar, avatarSize: 40 })
        Column({ space: 2 }) {
          Text(sender.name).fontSize(15).lineHeight(20).fontColor($r('app.color.os_text_primary'))
            .width('100%').direction(this.ui.direction).textAlign(TextAlign.Start)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(messagePinDate(pin.messageRefer.createTime, this.ui.language)).fontSize(13).lineHeight(18)
            .fontColor($r('app.color.os_text_tertiary')).width('100%').textAlign(TextAlign.Start)
            .direction(this.ui.direction)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.direction(this.ui.direction).alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.direction(this.ui.direction).layoutWeight(1).onClick(() => this.locate(pin))
      this.moreButton(pin)
    }.direction(this.ui.direction).width('100%')
      .padding({ start: LengthMetrics.vp(4), end: LengthMetrics.vp(4) })
  }

  @Builder private moreButton(pin: V2NIMMessagePin) {
    Button({ type: ButtonType.Circle }) {
      OsIcon({ source: $r('app.media.os_chat_more'), iconSize: 20, tint: $r('app.color.os_text_secondary') })
    }.width(32).height(32).padding(0).backgroundColor(Color.Transparent).focusOnTouch(false)
      .accessibilityText($r('app.string.os_more'))
      .onClick(() => {
        const id = pin.messageRefer.messageClientId
        this.menuPinId = this.menuPinId === id ? '' : id
      })
      .bindMenu(this.menuPinId === pin.messageRefer.messageClientId, this.pinMenu(pin), {
        onDisappear: () => { if (this.menuPinId === pin.messageRefer.messageClientId) { this.menuPinId = '' } }
      })
  }

  @Builder private pinMenu(pin: V2NIMMessagePin) {
    Menu() {
      MenuItem({ startIcon: $r('app.media.os_menu_mark'), content: $r('app.string.os_msg_unpin') })
        .enabled(!this.loading && !this.locating && this.pins.canUnpin(pin)).onClick(() => {
          this.menuPinId = ''
          this.unpin(pin)
        })
    }.direction(this.ui.direction)
  }

  @Builder private pageHeader() {
    Stack() {
      ChatGlass().width('100%').height(60)
      Row({ space: 12 }) {
        OsGlassButton({ source: $r('app.media.os_chat_back'), label: $r('app.string.os_back'), onPress: () => this.stack.pop() })
        Text($r('app.string.os_msg_pinned_title')).fontSize(17).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.os_text_primary')).textAlign(TextAlign.Center).direction(this.ui.direction)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Blank().width(44).height(44)
      }.direction(this.ui.direction).width('100%').height(60)
        .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
    }.width('100%').height(60)
  }

  build() {
    NavDestination() {
      RelativeContainer() {
        if (this.loading || this.failed || this.pins.items.length === 0) {
          Column() {
            OsEmpty({ title: this.failed ? $r('app.string.os_load_failed') : $r('app.string.os_msg_no_pins'),
              loading: this.loading, retry: this.failed, onRetry: () => this.load() })
          }.id('pin-empty-body').width('100%').height('100%').padding({ top: 68 })
            .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        } else {
          List({ space: 12 }) {
            ForEach(this.pins.items, (pin: V2NIMMessagePin) => {
              ListItem() { this.pinCard(pin) }
            }, (pin: V2NIMMessagePin): string => pin.messageRefer.messageClientId)
          }.id('pin-list-body').width('100%').height('100%')
            .padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) }).contentStartOffset(72).contentEndOffset(24)
            .scrollBar(BarState.Off)
            .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        }
        Column() {
          this.pageHeader()
        }.id('pin-list-header').width('100%')
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      const params = context.pathInfo.param as ChatRouteParams
      this.session = this.state.session(params?.conversationId ?? '')
    }).onShown(() => this.start()).onHidden(() => this.stop()).onDisAppear(() => this.stop())
  }
}
