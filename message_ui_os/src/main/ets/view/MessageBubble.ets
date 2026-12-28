import { V2NIMMessageQuickComment, V2NIMMessageImageAttachment } from '@nimsdk/base'
import { LengthMetrics } from '@kit.ArkUI'
import { OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageModel, ReactionCount } from '../model/MessageModel'
import { MessageBody } from './MessageBody'
import { MessageQuote } from './MessageQuote'
import { MessageReactions } from './MessageReactions'
import { canReact } from '../logic/MessagePolicy'
import { messageReactionWidth, reactionWidths } from './ReactionMetrics'
import { reactionLayoutHeight, reactionWidthLimit, stableReactionIndices } from './ReactionLayout'
import { standaloneEmoji, messageMediaSize, messageBodyAlignsEnd } from './MessagePresentation'

/** 列表与操作浮层共用的唯一气泡，外部只约束maxWidth，不强制宽高。 */
@ComponentV2
export struct MessageBubble {
  @Param @Require model: MessageModel
  @Param accountId: string = ''
  @Param viewportWidth: number = 402
  @Param maxWidth: number = 330
  @Param historyContent: boolean = false
  @Param forceIncoming: boolean = false
  @Param contentViewportHeight: number = 0
  @Param contentViewportWidth: number = 0
  @Event onBodyHeight: (height: number) => void = () => {}
  @Event onOpen: (model: MessageModel) => void = () => {}
  @Event onReply: (model: MessageModel) => void = () => {}
  @Event onLink: (url: string) => void = () => {}
  @Event onReaction: (model: MessageModel, index: number) => void = () => {}
  @Event onAddReaction: (model: MessageModel) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared

  @Local reactionRows: ReactionCount[] = []
  @Local contentWidth: number = 0
  private measureContentWidth(area: Area): void {
    const width = Number(area.width)
    if (Number.isFinite(width) && width > 0 && Math.abs(width - this.contentWidth) > 0.5) { this.contentWidth = width }
  }
  aboutToAppear(): void { this.updateReactions() }
  @Monitor('model', 'model.reactions', 'accountId')
  private updateReactions(): void {
    const incoming = this.model.reactionCounts(this.accountId)
    const indices = stableReactionIndices(this.reactionRows.map((row: ReactionCount): number => row.index),
      this.model.reactions.slice().sort((left: V2NIMMessageQuickComment, right: V2NIMMessageQuickComment): number =>
        left.createTime - right.createTime).map((row: V2NIMMessageQuickComment): number => row.index))
    this.reactionRows = indices.map((index: number): ReactionCount => incoming.find((row: ReactionCount): boolean => row.index === index)!)
  }

  private outgoing(): boolean { return this.model.message.isSelf && !this.forceIncoming }

  private bare(): boolean {
    return (((this.model.message.messageType === 1 || this.model.message.messageType === 3) &&
      !this.model.reply && !this.model.replyMissing) || standaloneEmoji(this.model))
  }

  private hasReactions(): boolean {
    return !this.historyContent && this.model.reactionCounts(this.accountId).length > 0 &&
      canReact(this.model.message.messageType, this.model.recalled, this.model.reactionBlocked)
  }

  @Builder private contents() {
    if (this.model.reply || this.model.replyMissing) {
      MessageQuote({ model: this.model.reply, outgoing: this.outgoing(),
        maxWidth: Math.max(24, this.maxWidth - 24), onLocate: (model: MessageModel) => this.onReply(model) })
        .alignSelf(ItemAlign.Start)
        .margin({ bottom: 7 })
    }
    MessageBody({ model: this.model, maxWidth: Math.max(24, this.maxWidth - (this.bare() ? 0 : 24)),
      historyContent: this.historyContent, forceIncoming: this.forceIncoming, onOpen: (model: MessageModel) => this.onOpen(model),
      onLink: (url: string) => this.onLink(url) })
  }

  private reactionLimit(): number {
    let mediaWidth: number | undefined = undefined
    if (this.model.message.messageType === 1 || this.model.message.messageType === 3) {
      const attachment = this.model.message.attachment as V2NIMMessageImageAttachment | undefined
      mediaWidth = messageMediaSize(attachment?.width ?? 0, attachment?.height ?? 0,
        Math.max(24, this.maxWidth - (this.bare() ? 0 : 24))).width
    }
    return reactionWidthLimit(this.viewportWidth, this.maxWidth, mediaWidth, this.contentWidth)
  }
  private reactionWidth(): number {
    return this.hasReactions() ? messageReactionWidth(this.reactionRows, this.reactionLimit()) : 0
  }
  private reactionHeight(): number {
    if (!this.hasReactions()) { return 0 }
    return reactionLayoutHeight(reactionWidths(this.reactionRows, this.reactionLimit()), this.reactionWidth()) - 6
  }

  @Builder private reactions() {
    if (this.hasReactions()) {
      MessageReactions({ model: this.model, reactionRows: this.reactionRows, accountId: this.accountId, viewportWidth: this.viewportWidth,
        maxWidth: this.reactionLimit(),
        onReaction: (model: MessageModel, index: number) => this.onReaction(model, index),
        onAddReaction: (model: MessageModel) => this.onAddReaction(model) })
        .margin({ top: -6 })
    }
  }

  build() {
    Column() {
      Column() {
      if (this.contentViewportHeight > 0) {
        Scroll() {
          Column() { this.contents() }
            .direction(this.ui.direction)
            .alignItems(HorizontalAlign.Start)
            .onAreaChange((_old: Area, area: Area) => this.measureContentWidth(area))
        }.id(`message-focus-scroll-${this.model.message.messageClientId}`)
          .width(Math.max(1, this.contentViewportWidth - (this.bare() ? 0 : 24)))
          .height(Math.max(1, this.contentViewportHeight - this.reactionHeight() - (this.bare() ? 0 : 16)))
          .scrollable(ScrollDirection.Vertical).scrollBar(BarState.Auto).edgeEffect(EdgeEffect.None)
      } else {
        Column() { this.contents() }
          .direction(this.ui.direction)
          .alignItems(messageBodyAlignsEnd(this.outgoing(), this.model.message.messageType) ?
            HorizontalAlign.End : HorizontalAlign.Start)
          .onAreaChange((_old: Area, area: Area) => this.measureContentWidth(area))
      }
    }.direction(this.ui.direction)
      .alignItems(messageBodyAlignsEnd(this.outgoing(), this.model.message.messageType) ?
        HorizontalAlign.End : HorizontalAlign.Start)
      .constraintSize({ minWidth: this.bare() ? 0 : this.reactionWidth(), maxWidth: this.maxWidth })
      .padding(this.bare() ? 0 : { start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(8), bottom: LengthMetrics.vp(8) })
      .borderRadius(this.bare() ? 20 : {
        topLeft: (this.outgoing() === (this.ui.direction === Direction.Rtl)) ? 4 : 20,
        topRight: (this.outgoing() === (this.ui.direction !== Direction.Rtl)) ? 4 : 20,
        bottomLeft: 20, bottomRight: 20
      })
      .onAreaChange((_old: Area, area: Area) => this.onBodyHeight(Number(area.height)))
      .backgroundColor(this.bare() ? Color.Transparent : this.outgoing() ?
        $r('app.color.os_bubble_outgoing') : $r('app.color.os_bubble_incoming'))
      this.reactions()
    }.direction(this.ui.direction).alignItems(this.outgoing() ? HorizontalAlign.End : HorizontalAlign.Start)
      .constraintSize({ maxWidth: this.maxWidth })
  }
}
