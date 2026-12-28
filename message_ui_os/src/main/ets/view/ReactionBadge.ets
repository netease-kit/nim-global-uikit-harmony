import { reactionCountLabel } from './ReactionLayout'
import { LengthMetrics } from '@kit.ArkUI'
import { OsEmojiCatalog, OsUiState } from '@nimkit-overseas/chat_core_os'

/** 四态只依赖SDK投影的count/hasSelf；单条圆形隐藏数字，标数按位数使用三档宽度胶囊；本人参与用蓝色描边，不再用浅蓝底。 */
@ComponentV2
export struct ReactionBadge {
  @Param @Require index: number
  @Param badgeWidth: number = 28
  @Param count: number = 1
  @Param hasSelf: boolean = false
  @Event onPress: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared

  build() {
    Button({ type: this.count > 1 ? ButtonType.Capsule : ButtonType.Circle }) {
      Row({ space: 4 }) {
        Image(OsEmojiCatalog.byIndex(this.index)?.icon).width(16).height(16).draggable(false)
        if (this.count > 1) {
          Text(reactionCountLabel(this.count)).fontSize(12).lineHeight(18).direction(Direction.Ltr)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .width(this.count > 99 ? 24 : this.count > 9 ? 16 : 8).textAlign(TextAlign.Center)
            .fontColor($r('app.color.os_text_primary'))
        }
      }.direction(this.ui.direction).height(24)
        .padding({ start: LengthMetrics.vp(this.count > 1 ? 6 : 4), end: LengthMetrics.vp(this.count > 1 ? 6 : 4) }).justifyContent(FlexAlign.Center)
    }.width(this.badgeWidth).height(28).padding(0).borderRadius(14)
      .backgroundColor($r('app.color.os_reaction_background'))
      .border({ width: 2, color: this.hasSelf ? $r('app.color.os_reaction_self_border') : Color.Transparent, radius: 14 })
      .outline({ width: this.hasSelf ? 1 : 2, color: $r('app.color.os_background'), radius: 16 })
      .accessibilityText(`${OsEmojiCatalog.byIndex(this.index)?.token ?? ''} ${this.count}`)
      .accessibilityChecked(this.hasSelf).onClick(() => this.onPress())
  }
}
