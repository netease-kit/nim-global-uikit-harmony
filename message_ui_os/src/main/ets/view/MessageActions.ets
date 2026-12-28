import { LengthMetrics } from '@kit.ArkUI'
import { OsEmoji, OsEmojiCatalog, OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { ChatSession } from '../state/ChatSession'
import { MessageState } from '../state/MessageState'
import { canCopy, canForward, canReact, canRecall, canReply, canSave } from '../logic/MessagePolicy'
import { MessageBubble } from './MessageBubble'
import { MessageGeometry } from './MessageGeometry'
import { MessageActionPlacement, MESSAGE_FLY_DURATION, messageFlyShift, placeMessageActions } from './MessageActionLayout'

@ComponentV2
export struct ReactionPicker {
  @Param expanded: boolean = false
  @Param panelHeight: number = 240
  @Event onExpanded: (value: boolean) => void = () => {}
  @Event onReaction: (index: number) => void = () => {}
  build() {
    Column() {
      Row() {
        ForEach(OsEmojiCatalog.quick(), (emoji: OsEmoji) => {
          Button({ type: ButtonType.Circle }) {
            Image(emoji.icon).width(28).height(28).objectFit(ImageFit.Contain).draggable(false)
          }.width(40).height(40).backgroundColor(Color.Transparent)
            .accessibilityText(emoji.token).onClick(() => this.onReaction(emoji.index))
        }, (emoji: OsEmoji): string => emoji.index.toString())
        Button({ type: ButtonType.Circle }) {
          OsIcon({ source: this.expanded ? $r('app.media.os_close') : $r('app.media.os_plus'),
            iconSize: 20, tint: $r('app.color.os_text_secondary') })
        }.width(40).height(40).backgroundColor(Color.Transparent)
          .accessibilityText(this.expanded ? $r('app.string.os_msg_less_reactions') : $r('app.string.os_msg_more_reactions'))
          .onClick(() => this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut },
            () => this.onExpanded(!this.expanded)))
      }.height(56).padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8) })
        .justifyContent(FlexAlign.SpaceBetween).width('100%')
      if (this.expanded) {
        Divider().color($r('app.color.os_border')).margin({ left: 12, right: 12 })
        Grid() {
          ForEach(OsEmojiCatalog.all(), (emoji: OsEmoji) => {
            GridItem() {
              Button({ type: ButtonType.Circle }) {
                Image(emoji.icon).width(28).height(28).draggable(false)
              }.width(40).height(40).backgroundColor(Color.Transparent).accessibilityText(emoji.token)
                .onClick(() => this.onReaction(emoji.index))
            }.height(40)
          }, (emoji: OsEmoji): string => emoji.index.toString())
        }.columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr').rowsGap(12)
          .height(Math.max(40, this.panelHeight - 72)).width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 }).scrollBar(BarState.Off)
      }
    }.width('100%').backgroundColor($r('app.color.os_background')).borderRadius(28).clip(true)
      .border({ width: 0.5, color: $r('app.color.os_border') })
      .shadow({ radius: 12, color: $r('app.color.os_shadow'), offsetY: 2 })
  }
}

/** 菜单只负责操作与避让；焦点气泡与列表共享同一渲染器。 */
@ComponentV2
export struct MessageActions {
  @Param @Require session: ChatSession
  @Param @Require model: MessageModel
  @Param geometry: MessageGeometry = new MessageGeometry()
  @Param reactionOnly: boolean = false
  @Param viewportWidth: number = 402
  @Param viewportHeight: number = 800
  @Param pinned: boolean = false
  @Param pinEnabled: boolean = false
  @Event onPin: (model: MessageModel) => void = () => {}
  @Local moreVisible: boolean = false
  @Event onForward: (model: MessageModel) => void = () => {}
  @Event onDelete: (model: MessageModel) => void = () => {}
  @Event onReply: (model: MessageModel) => void = () => {}
  @Event onCopy: (model: MessageModel) => void = () => {}
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local shiftX: number = 0
  @Local shiftY: number = 0
  private flyStarted: boolean = false

  aboutToAppear(): void {
    const placement = this.placement()
    const shift = messageFlyShift(this.geometry.x, this.geometry.y, placement.bubbleX, placement.bubbleTop)
    this.shiftX = shift.x
    this.shiftY = shift.y
  }
  /** 仅在排布位置偏离原消息位置时，从原气泡位置飞向计算位置。 */
  private flyToPlacement(): void {
    if (this.flyStarted) { return }
    this.flyStarted = true
    if (this.shiftX === 0 && this.shiftY === 0) { return }
    this.getUIContext().animateTo({ duration: MESSAGE_FLY_DURATION, curve: Curve.EaseOut }, () => {
      this.shiftX = 0
      this.shiftY = 0
    })
  }
  private replyAllowed(): boolean {
    return canReply(this.model.message.messageType, this.model.recalled, this.model.message.sendingState)
  }
  private forwardAllowed(): boolean {
    return canForward(this.model.message.messageType, this.model.recalled, this.model.forwardBlocked, this.model.customType)
  }
  private favorite(): void {
    this.state.saveMessages(this.session, [this.model]).then((saved: boolean) => {
      if (saved) { this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_favorited') }) }
    }).catch(() => { this.session.actionFailed = true })
  }
  private recallAllowed(): boolean {
    return canRecall(this.model.message.isSelf, this.model.recalled, this.model.message.sendingState !== 1,
      this.model.message.createTime, Date.now(), this.state.recallWindow, this.model.message.messageType)
  }
  private confirmRecall(): void {
    this.session.closeMenu()
    AlertDialog.show({
      title: $r('app.string.os_msg_recall_title'), message: $r('app.string.os_msg_recall_confirm'),
      primaryButton: { value: $r('app.string.os_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.os_msg_unsend'), fontColor: $r('app.color.os_danger'),
        action: () => { this.state.recallMessage(this.session, this.model) } }
    })
  }
  private menuHeight(): number {
    return 32 + 48 * (1 + (canCopy(this.model.message.messageType, this.model.recalled, this.model.multiLine ? 102 : 0) ? 1 : 0) + (this.replyAllowed() ? 1 : 0) + (this.forwardAllowed() ? 1 : 0) + (this.recallAllowed() ? 1 : 0))
  }
  private secondaryHeight(): number {
    return 30 + 48 * (2 +
      (this.model.selectable ? 1 : 0) +
      (canSave(this.model.message.messageType, this.model.recalled, this.model.message.sendingState) ? 1 : 0))
  }
  private placement(): MessageActionPlacement {
    return placeMessageActions({ viewportWidth: this.viewportWidth, viewportHeight: this.viewportHeight,
      bubbleX: this.geometry.x, bubbleY: this.geometry.y, bubbleWidth: this.geometry.width,
      bubbleHeight: this.geometry.height, reactionHeight: canReact(this.model.message.messageType,
        this.model.recalled, this.model.reactionBlocked) ? (this.session.reactionExpanded ? 240 : 56) : 0,
      menuHeight: this.reactionOnly ? 0 : this.menuHeight(),
      secondaryHeight: !this.reactionOnly && this.moreVisible ? this.secondaryHeight() : 0,
      outgoing: this.model.message.isSelf, rtl: this.ui.direction === Direction.Rtl, reactionExpanded: this.session.reactionExpanded })
  }

  @Builder
  private action(label: ResourceStr, icon: Resource, actionEnabled: boolean, onAction: () => void) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 6 }) {
        Stack() { OsIcon({ source: icon, iconSize: 32, tint: $r('app.color.os_text_primary') }) }.width(32).height(32)
        Text(label).fontSize(16).lineHeight(26).fontColor($r('app.color.os_text_primary'))
          .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Start)
      }.direction(this.ui.direction).width('100%')
    }.width('100%').height(48).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(12) })
      .backgroundColor(Color.Transparent).borderRadius(0).enabled(actionEnabled).onClick(onAction)
  }
  @Builder
  private primaryContent() {
    Column() {
      if (this.replyAllowed()) {
        this.action($r('app.string.os_msg_reply'), $r('app.media.os_menu_reply'), this.session.inputAllowed, () => this.onReply(this.model))
      }
      if (this.forwardAllowed()) {
        this.action($r('app.string.os_msg_forward'), $r('app.media.os_menu_forward'), this.session.inputAllowed, () => this.onForward(this.model))
      }
      if (canCopy(this.model.message.messageType, this.model.recalled, this.model.multiLine ? 102 : 0)) {
        this.action($r('app.string.os_msg_copy'), $r('app.media.os_menu_copy'), true, () => this.onCopy(this.model))
      }
      if (this.recallAllowed()) {
        this.action($r('app.string.os_msg_unsend'), $r('app.media.os_menu_unsend'), this.state.sdkReady,
          () => this.confirmRecall())
      }
      this.action($r('app.string.os_more'), $r('app.media.os_menu_more'), true,
        () => this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => { this.moreVisible = !this.moreVisible }))
    }.width('100%').padding({ top: 12, bottom: 20 })
  }
  @Builder
  private secondaryContent() {
    Column() {
      this.action($r('app.string.os_delete'), $r('app.media.os_menu_delete'), this.state.sdkReady, () => this.onDelete(this.model))
      this.action(this.pinned ? $r('app.string.os_msg_unpin') : $r('app.string.os_msg_mark'),
        $r('app.media.os_menu_mark'), this.pinEnabled, () => this.onPin(this.model))
      if (this.model.selectable) {
        this.action($r('app.string.os_msg_select'), $r('app.media.os_menu_select'), true, () => this.session.startSelection(this.model))
      }
      if (canSave(this.model.message.messageType, this.model.recalled, this.model.message.sendingState)) {
        this.action($r('app.string.os_msg_favorite'), $r('app.media.os_menu_favorite'), this.state.sdkReady,
          () => this.favorite())
      }
    }.width('100%').padding({ top: 12, bottom: 18 })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {}.width('100%').height('100%').backgroundColor($r('app.color.os_chat_scrim'))
        .onClick(() => this.session.closeMenu())
      if (this.placement().reactionHeight > 0) {
        ReactionPicker({ expanded: this.session.reactionExpanded, panelHeight: this.placement().reactionHeight,
          onExpanded: (value: boolean) => {
            if (this.reactionOnly && !value) { this.session.closeMenu() } else { this.session.reactionExpanded = value }
          },
          onReaction: (index: number) => { this.state.toggleReaction(this.session, this.model, index) } })
          .width(this.placement().reactionWidth).height(this.placement().reactionHeight)
          .position({ x: this.placement().reactionLeft, y: this.placement().reactionTop })
      }
      Column() {
        MessageBubble({ model: this.model, accountId: this.state.accountId, viewportWidth: this.viewportWidth, maxWidth: this.geometry.maxWidth,
          contentViewportHeight: this.geometry.height - this.placement().bubbleHeight > 0.5 ? this.placement().bubbleHeight : 0,
          contentViewportWidth: this.geometry.width,
              onReaction: (model: MessageModel, index: number) => this.state.toggleReaction(this.session, model, index),
          onAddReaction: () => { this.session.reactionExpanded = true } })
      }.id('message-focus').width(this.geometry.width).constraintSize({ maxHeight: this.placement().bubbleHeight }).clip(true)
        .position({ x: this.placement().bubbleX, y: this.placement().bubbleTop })
        .translate({ x: this.shiftX, y: this.shiftY })
        .onAppear(() => this.flyToPlacement())
      if (!this.reactionOnly) {
      Scroll() { this.primaryContent() }
        .width(this.placement().menuWidth).height(this.placement().menuViewportHeight).scrollBar(BarState.Off)
        .backgroundColor($r('app.color.os_background')).borderRadius(20).clip(true)
        .border({ width: 0.5, color: $r('app.color.os_border') })
        .shadow({ radius: 12, color: $r('app.color.os_shadow'), offsetY: 2 })
        .position({ x: this.placement().menuLeft, y: this.placement().menuTop })
      }
      if (!this.reactionOnly && this.moreVisible) {
        Scroll() { this.secondaryContent() }
          .width(this.placement().secondaryWidth).height(this.placement().secondaryViewportHeight).scrollBar(BarState.Off)
          .backgroundColor($r('app.color.os_background')).borderRadius(20).clip(true)
          .border({ width: 0.5, color: $r('app.color.os_border') })
          .shadow({ radius: 12, color: $r('app.color.os_shadow'), offsetY: 2 })
          .position({ x: this.placement().secondaryLeft, y: this.placement().secondaryTop })
          .transition(TransitionEffect.OPACITY)
      }
    }.width('100%').height('100%').direction(this.ui.direction).transition(TransitionEffect.OPACITY)
  }
}
