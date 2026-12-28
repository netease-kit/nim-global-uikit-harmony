import { V2NIMConversationType } from '@nimsdk/base'
import { LengthMetrics } from '@kit.ArkUI'
import { OsAvatar, OsTeamAvatar, OsIcon, OsUiState, formatConversationTime } from '@nimkit-overseas/chat_core_os'
import { conversationSummary } from '../model/ConversationSummary'
import { ConversationModel } from '../model/ConversationModel'

/** 会话行仅使用原生横滑操作：免打扰、置顶、删除；静音动作带斜线，解除静音用普通铃铛，取消置顶带斜线。 */
@ComponentV2
export struct ConversationRow {
  @Require @Param model: ConversationModel
  @Param mentioned: boolean = false
  @Param online: boolean = false
  @Param offline: boolean = false
  @Event onObservePresence: (model: ConversationModel) => void = () => {}
  @Param summary: ResourceStr = ''
  @Event onOpen: (model: ConversationModel) => void = () => {}
  @Event onMute: (model: ConversationModel) => void = () => {}
  @Event onDelete: (model: ConversationModel) => void = () => {}
  @Event onPin: (model: ConversationModel) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Local swiping: boolean = false

  private muteLabel(): Resource {
    return this.model.conversation.mute ? $r('app.string.os_unmute') : $r('app.string.os_mute')
  }
  private muteIcon(): Resource {
    return this.model.conversation.mute ? $r('app.media.os_conversation_swipe_unmute') : $r('app.media.os_conversation_swipe_mute')
  }
  private pinLabel(): Resource {
    return this.model.conversation.stickTop ? $r('app.string.os_unpin') : $r('app.string.os_pin')
  }
  private pinIcon(): Resource {
    return this.model.conversation.stickTop ? $r('app.media.os_conversation_swipe_unpin') : $r('app.media.os_conversation_swipe_pin')
  }

  @Builder
  private unreadMarker() {
    if (this.model.conversation.unreadCount > 0) {
      if (this.model.conversation.mute) {
        Blank().width(8).height(8).borderRadius(4).backgroundColor($r('app.color.os_danger'))
          .translate({ x: this.ui.direction === Direction.Rtl ? -2 : 2, y: -2 })
      } else {
        Text(this.model.conversation.unreadCount > 99 ? '99+' : this.model.conversation.unreadCount.toString())
          .fontSize(10).fontColor($r('app.color.os_on_avatar')).textAlign(TextAlign.Center)
          .constraintSize({ minWidth: 18 }).height(18).borderRadius(9)
          .padding({ start: LengthMetrics.vp(4), end: LengthMetrics.vp(4) })
          .backgroundColor($r('app.color.os_danger'))
          .translate({ x: this.ui.direction === Direction.Rtl ? -4 : 4, y: -4 })
      }
    }
  }

  @Builder
  private identityTile() {
    Stack({ alignContent: this.ui.direction === Direction.Rtl ? Alignment.TopStart : Alignment.TopEnd }) {
      if (this.model.conversation.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_TEAM ||
        this.model.conversation.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM) {
        OsTeamAvatar({ teamId: this.model.conversation.conversationId, avatarSize: 40,
          name: this.model.conversation.name ?? '', avatar: this.model.conversation.avatar ?? '' })
      } else {
        OsAvatar({ accountId: this.model.conversation.conversationId, avatarSize: 40, online: this.online, offline: this.offline,
          onlineBorderColor: this.model.conversation.stickTop ? $r('app.color.os_surface') : $r('app.color.os_background'),
          name: this.model.conversation.name ?? '', avatar: this.model.conversation.avatar ?? '' })
      }
      this.unreadMarker()
    }.width(40).height(40).clip(false)
  }

  @Builder
  private headline() {
    Row({ space: 8 }) {
      Text(this.model.conversation.name || this.model.conversation.conversationId)
        .fontSize(16).fontColor($r('app.color.os_text_primary')).lineHeight(20)
        .direction(this.ui.direction).textAlign(TextAlign.Start)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      Text(formatConversationTime(this.model.conversation.lastMessage?.messageRefer?.createTime ??
        this.model.conversation.updateTime, Date.now(), this.ui.language))
        .fontSize(12).fontColor($r('app.color.os_text_tertiary')).maxLines(1)
        .constraintSize({ maxWidth: 88 }).textOverflow({ overflow: TextOverflow.Ellipsis })
        .direction(this.ui.language === 'ar' ? Direction.Rtl : Direction.Ltr).textAlign(TextAlign.End)
    }.direction(this.ui.direction).width('100%').height(20)
  }

  @Builder
  private previewLine() {
    Row({ space: 6 }) {
      Text() {
        if (this.mentioned && this.model.conversation.unreadCount > 0) {
          Span($r('app.string.os_mentioned_you')).fontColor($r('app.color.os_link'))
          Span('·')
        }
        Span(this.summary || conversationSummary(this.model.conversation.lastMessage))
      }
        .fontSize(13).lineHeight(20).fontColor($r('app.color.os_text_tertiary'))
        .direction(this.ui.direction).textAlign(TextAlign.Start)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      if (this.model.conversation.mute) {
        OsIcon({ source: $r('app.media.os_conversation_muted'), iconSize: 12, tint: $r('app.color.os_text_tertiary') })
      }
    }.direction(this.ui.direction).width('100%').height(20)
  }

  @Builder
  private separator() {
    Row() {
      Blank().width(52)
      Divider().strokeWidth(1).color($r('app.color.os_border')).layoutWeight(1)
    }.direction(this.ui.direction).width('100%').height(1)
      .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private swipeButton(source: Resource, label: Resource, background: ResourceColor, onPress: () => void, action: string) {
    Button({ type: ButtonType.Circle }) {
      OsIcon({ source: source, iconSize: 24, tint: $r('app.color.os_on_avatar') })
    }.id(`conversation-${action}-${this.model.conversation.conversationId}`).width(40).height(40).padding(0)
      .backgroundColor(background)
      .accessibilityText(label).onClick(onPress)
  }

  @Builder
  private swipeTray() {
    Row({ space: 10 }) {
      this.swipeButton(this.muteIcon(), this.muteLabel(), $r('app.color.os_muted_action'), () => this.onMute(this.model), 'mute')
      this.swipeButton(this.pinIcon(), this.pinLabel(), $r('app.color.os_pin_action'), () => this.onPin(this.model), 'pin')
      this.swipeButton($r('app.media.os_conversation_swipe_delete'), $r('app.string.os_delete'), $r('app.color.os_danger'), () => this.onDelete(this.model), 'delete')
    }.direction(this.ui.direction).height(64)
      .padding({ start: LengthMetrics.vp(10), end: LengthMetrics.vp(8) })
  }

  @Builder
  private rowSurface() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row({ space: 12 }) {
        this.identityTile()
        Column({ space: 4 }) {
          this.headline()
          this.previewLine()
        }.direction(this.ui.direction).layoutWeight(1).height(44)
      }.direction(this.ui.direction).width('100%').height(64)
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      if (!this.swiping && !this.model.selected) { this.separator() }
    }.width('100%').height(64)
      .backgroundColor(this.swiping || this.model.selected || this.model.conversation.stickTop ?
        $r('app.color.os_surface') : $r('app.color.os_background'))
      .borderRadius(this.swiping || this.model.selected ? 20 : 0).clip(this.swiping || this.model.selected)
      // 原生互斥识别吞掉长按，避免松手时误触发进入会话；长按不产生菜单或业务动作。
      .gesture(GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ duration: 500 }).onAction(() => {}),
        TapGesture().onAction(() => this.onOpen(this.model))))
  }

  build() {
    ListItem() { this.rowSurface() }
      .onVisibleAreaChange([0], (visible: boolean, ratio: number) => { if (visible && ratio > 0) { this.onObservePresence(this.model) } })
      .swipeAction({ end: this.swipeTray, onOffsetChange: (offset: number) => {
        const swiping = Math.abs(offset) > 0.5
        if (this.swiping !== swiping) { this.swiping = swiping }
      } })
  }
}
