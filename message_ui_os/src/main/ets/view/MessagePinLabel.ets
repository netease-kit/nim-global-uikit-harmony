import { OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'

/** 独占一行；调用方将它放在气泡及快捷评论下方。 */
@ComponentV2
export struct MessagePinLabel {
  @Param operatorName: string = ''
  @Param maxWidth: number = 330
  @Local ui: OsUiState = OsUiState.shared

  build() {
    Row({ space: 6 }) {
      OsIcon({ source: $r('app.media.os_msg_pin_outline'), iconSize: 12, tint: $r('app.color.os_link') })
      Text($r('app.string.os_msg_pinned_by', this.operatorName)).fontSize(13).lineHeight(18)
        .fontColor($r('app.color.os_mark_label')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: Math.max(24, this.maxWidth - 18) }).textAlign(TextAlign.Start)
    }.direction(this.ui.direction).constraintSize({ maxWidth: this.maxWidth })
  }
}
