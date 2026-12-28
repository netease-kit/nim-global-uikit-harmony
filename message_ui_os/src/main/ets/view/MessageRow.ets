import { LengthMetrics } from '@kit.ArkUI'
import { OsAvatar, OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { MessageBubble } from './MessageBubble'
import { MessagePinLabel } from './MessagePinLabel'
import { MessageReadState } from './MessageReadState'
import { MessageNotification } from './MessageNotification'
import { MessageGeometry } from './MessageGeometry'
import { messageBubbleMaxWidth } from './MessagePresentation'

@ComponentV2
export struct MessageRow {
  @Param @Require model: MessageModel
  @Param accountId: string = ''
  @Param group: boolean = false
  @Param showAvatar: boolean = true
  @Param startsAfterTime: boolean = false
  @Param selecting: boolean = false
  @Param selected: boolean = false
  @Param highlighted: boolean = false
  @Param focusHidden: boolean = false
  @Param pinOperator: string = ''
  @Param receiptVisible: boolean = true
  @Param historyContent: boolean = false
  @Param forceIncoming: boolean = false
  @Event onOpen: (model: MessageModel) => void = () => {}
  @Event onAvatar: (model: MessageModel) => void = () => {}
  @Event onLongPress: (model: MessageModel, geometry: MessageGeometry) => void = () => {}
  @Event onSelect: (model: MessageModel) => void = () => {}
  @Event onReply: (model: MessageModel) => void = () => {}
  @Event onReaction: (model: MessageModel, index: number) => void = () => {}
  @Event onAddReaction: (model: MessageModel, geometry: MessageGeometry) => void = () => {}
  @Event onReceipt: (model: MessageModel) => void = () => {}
  @Event onRetry: (model: MessageModel) => void = () => {}
  @Event onReedit: (model: MessageModel) => void = () => {}
  @Event onLink: (url: string) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Local availableWidth: number = 360
  @Local bodyHeight: number = 0
  @Local visualHeight: number = 0
  private geometry: MessageGeometry = new MessageGeometry()

  private outgoing(): boolean { return this.model.message.isSelf && !this.forceIncoming }
  private bubbleWidth(): number { return messageBubbleMaxWidth(this.availableWidth, this.group && !this.outgoing(), this.selecting) }
  private hasSelectionAvatar(): boolean { return this.group && !this.outgoing() && this.showAvatar }

  private currentGeometry(): MessageGeometry {
    return new MessageGeometry(this.geometry.x, this.geometry.y, this.geometry.width, this.geometry.height, this.bubbleWidth())
  }

  @Builder
  private metadata() {
    if (this.model.message.sendingState === 3) {
      if (this.model.transferProgress > 0) {
        Progress({ value: this.model.transferProgress, total: 100, type: ProgressType.Ring })
          .width(16).height(16).color($r('app.color.os_link'))
          .style({ strokeWidth: 2 }).accessibilityText($r('app.string.os_msg_sending'))
      } else {
        LoadingProgress().width(16).height(16).color($r('app.color.os_link'))
          .accessibilityText($r('app.string.os_msg_sending'))
      }
    } else if (this.model.message.sendingState === 2) {
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: $r('app.media.os_message_send_failed'), iconSize: 18, tint: $r('app.color.os_danger') })
      }.id(`message-send-failed-${this.model.message.messageClientId}`).width(24).height(24).padding(0)
        .backgroundColor(Color.Transparent).accessibilityText($r('app.string.os_msg_retry'))
        .onClick(() => this.onRetry(this.model))
    } else if (this.receiptVisible) {
      MessageReadState({ model: this.model, group: this.group, onReceipt: (model: MessageModel) => this.onReceipt(model) })
    }
  }

  @Builder
  private bubble() {
    MessageBubble({ model: this.model, accountId: this.accountId, viewportWidth: this.availableWidth, maxWidth: this.bubbleWidth(), historyContent: this.historyContent,
      forceIncoming: this.forceIncoming,
      onBodyHeight: (height: number) => { if (this.bodyHeight !== height) { this.bodyHeight = height } },
      onOpen: (model: MessageModel) => this.onOpen(model), onReply: (model: MessageModel) => this.onReply(model),
      onLink: (url: string) => this.onLink(url),
      onReaction: (model: MessageModel, index: number) => this.onReaction(model, index),
      onAddReaction: (model: MessageModel) => this.onAddReaction(model, this.currentGeometry()) })
      .id(`message-source-${this.model.message.messageClientId}`).opacity(this.focusHidden ? 0 : 1)
      .onAreaChange((_oldArea: Area, area: Area) => {
        const height = Number(area.height)
        if (this.visualHeight !== height) { this.visualHeight = height }
        this.geometry = new MessageGeometry(Number(area.globalPosition.x), Number(area.globalPosition.y),
          Number(area.width), Number(area.height), this.bubbleWidth())
      })
      .gesture(LongPressGesture({ repeat: false, duration: 500 }).onAction(() => {
        if (!this.selecting) { this.onLongPress(this.model, this.currentGeometry()) }
      }))
  }

  @Builder
  private messageVisual() {
    if (this.model.recalled) {
      Row({ space: 5 }) {
        Text(this.outgoing() ? $r('app.string.os_msg_you_recalled') : $r('app.string.os_msg_recalled'))
          .fontSize(12).fontColor($r('app.color.os_text_tertiary'))
        if (this.outgoing() && this.model.originalText) {
          Button($r('app.string.os_msg_reedit')).fontSize(12).fontColor($r('app.color.os_link'))
            .backgroundColor(Color.Transparent).height(28).padding(0).onClick(() => this.onReedit(this.model))
        }
      }.direction(this.ui.direction).width('100%').justifyContent(FlexAlign.Center).padding({ top: 8, bottom: 8 })
    } else if (this.model.message.messageType === 5 || this.model.message.messageType === 10) {
      MessageNotification({ model: this.model, accountId: this.accountId })
    } else {
      Column() {
        Row({ space: 4 }) {
          if (this.selecting) {
            Stack() {
              if (this.selected) { OsIcon({ source: $r('app.media.os_check'), iconSize: 14, tint: $r('app.color.os_on_selection') }) }
            }.width(20).height(20).borderRadius(10).border({ width: 1, color: this.selected ?
              $r('app.color.os_link') : $r('app.color.os_border') }).backgroundColor(this.selected ?
              $r('app.color.os_link') : Color.Transparent)
              .opacity(this.model.selectable ? 1 : 0.3)
              .alignSelf(this.hasSelectionAvatar() ? ItemAlign.Start : ItemAlign.Center)
              .margin({ top: this.hasSelectionAvatar() ? 6 : 0 })
          }
          if (this.outgoing()) { Blank().layoutWeight(1) }
          if (this.group && !this.outgoing()) {
            if (this.showAvatar) {
              OsAvatar({ accountId: this.model.message.senderId, name: this.model.senderAvatarName,
                avatar: this.model.senderAvatar, avatarSize: 32 }).alignSelf(ItemAlign.Start)
                .onClick(() => { if (!this.selecting) { this.onAvatar(this.model) } })
            } else { Blank().width(32) }
          }
          if (this.outgoing()) {
            Column() { this.metadata() }
              .margin({ bottom: this.bodyHeight > 0 ? Math.max(0, this.visualHeight - this.bodyHeight) : 0 })
          }
          if (this.group && !this.outgoing()) {
            Column({ space: 6 }) {
              if (this.showAvatar) {
                Text(this.model.senderName).fontSize(12).lineHeight(18).height(18)
                  .fontColor($r('app.color.os_profile_sign')).direction(this.ui.direction).textAlign(TextAlign.Start)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: this.bubbleWidth() }).padding({ start: LengthMetrics.vp(4) })
              }
              this.bubble()
            }.direction(this.ui.direction).alignItems(HorizontalAlign.Start)
              .constraintSize({ maxWidth: this.bubbleWidth() })
          } else {
            this.bubble()
          }
          if (!this.outgoing()) { Blank().layoutWeight(1) }
        }.direction(this.ui.direction).width('100%').alignItems(VerticalAlign.Bottom)
          .onAreaChange((_oldArea: Area, newArea: Area) => {
            const width = Number(newArea.width)
            if (width > 0 && this.availableWidth !== width) { this.availableWidth = width }
          })
          .padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
        if (this.pinOperator) {
          Row() {
            if (this.outgoing()) { Blank().layoutWeight(1) }
            MessagePinLabel({ operatorName: this.pinOperator })
            if (!this.outgoing()) { Blank().layoutWeight(1) }
          }.direction(this.ui.direction).width('100%').opacity(this.focusHidden ? 0 : 1)
            .padding({ start: LengthMetrics.vp(12 + (this.group && !this.outgoing() ? 36 : 0) + (this.selecting ? 26 : 0)), end: LengthMetrics.vp(12), top: 4, bottom: 4 })
        }
      }.width('100%').padding({ top: this.startsAfterTime ? 0 : this.showAvatar ? 32 : 4 })
    }
  }

  build() {
    if (this.selecting) {
      Button({ type: ButtonType.Normal }) {
        Column() { this.messageVisual() }.width('100%')
          .enabled(false).accessibilityLevel('no-hide-descendants')
      }.width('100%').padding(0).borderRadius(0).backgroundColor(Color.Transparent).stateEffect(false)
        .enabled(this.model.selectable).accessibilityText(this.model.copyText || this.model.senderName).accessibilityChecked(this.selected)
        .onClick(() => this.onSelect(this.model))
    } else {
      Column() { this.messageVisual() }.width('100%')
        .backgroundColor(this.highlighted ? $r('app.color.os_message_locate_background') : Color.Transparent)
        .animation({ duration: this.highlighted ? 220 : 700, curve: Curve.EaseInOut })
    }
  }

}
