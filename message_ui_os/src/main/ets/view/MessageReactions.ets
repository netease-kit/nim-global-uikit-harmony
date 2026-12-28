import { ReactionBadge } from './ReactionBadge'
import { reactionBadgeWidth, reactionLineIndices } from './ReactionLayout'
import { reactionWidths, messageReactionWidth } from './ReactionMetrics'
import { LengthMetrics } from '@kit.ArkUI'
import { OsIcon, OsUiState, OsEmojiCatalog } from '@nimkit-overseas/chat_core_os'
import { MessageModel, ReactionCount } from '../model/MessageModel'

/** 列表与焦点浮层共用评论徽章，始终保留SDK索引、计数与操作。 */
@ComponentV2
export struct MessageReactions {
  @Param @Require model: MessageModel
  @Param accountId: string = ''
  @Param maxWidth: number = 330
  @Param viewportWidth: number = 402
  @Event onReaction: (model: MessageModel, index: number) => void = () => {}
  @Event onAddReaction: (model: MessageModel) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Param reactionRows: ReactionCount[] = []

  @Builder
  private addReaction() {
    Button({ type: ButtonType.Circle }) {
      OsIcon({ source: $r('app.media.os_reaction_add'), iconSize: 24, tint: $r('app.color.os_text_secondary') })
    }.id(`message-reaction-add-${this.model.message.messageClientId}`).width(28).height(28).padding(0).backgroundColor($r('app.color.os_reaction_background'))
      .outline({ width: 2, color: $r('app.color.os_background'), radius: 16 })
      .margin({ end: LengthMetrics.vp(4), bottom: LengthMetrics.vp(4) })
      .accessibilityText($r('app.string.os_msg_react')).onClick(() => this.onAddReaction(this.model))
  }

  @Computed get visibleRows(): ReactionCount[] {
    return this.reactionRows.filter((row: ReactionCount): boolean => OsEmojiCatalog.byIndex(row.index) !== undefined)
  }
  private layoutWidth(): number {
    return messageReactionWidth(this.visibleRows, this.maxWidth)
  }

  private lines(): number[][] {
    return reactionLineIndices(reactionWidths(this.visibleRows, this.maxWidth), this.layoutWidth())
  }
  @Builder
  private reactions() {
    Column() {
      ForEach(this.lines(), (line: number[]) => {
        Flex({ direction: FlexDirection.Row, justifyContent: FlexAlign.Start }) {
          ForEach(line, (index: number) => {
            if (index === 0) { this.addReaction() }
            else {
              ReactionBadge({ index: this.visibleRows[index - 1]?.index ?? -1, count: this.visibleRows[index - 1]?.count ?? 1,
                hasSelf: this.visibleRows[index - 1]?.hasSelf ?? false, badgeWidth: reactionBadgeWidth(this.visibleRows[index - 1]?.count ?? 1, Math.max(1, this.maxWidth - 4)),
                onPress: () => {
                  const row = this.visibleRows[index - 1]
                  if (row) { this.onReaction(this.model, row.index) }
                } })
                .margin({ end: LengthMetrics.vp(4), bottom: LengthMetrics.vp(4) })
                .transition(TransitionEffect.OPACITY)
            }
          }, (index: number): string => index.toString())
        }.direction(this.ui.direction).width('100%')
      }, (line: number[]): string => line.join(','))
    }.direction(this.ui.direction).width(this.layoutWidth())
  }

  build() { this.reactions() }
}
