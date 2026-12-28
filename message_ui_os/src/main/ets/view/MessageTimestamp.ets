import { LengthMetrics } from '@kit.ArkUI'
import { formatChatTimestamp, OsUiState } from '@nimkit-overseas/chat_core_os'

/** 聊天与合并记录共用日期语料，保留原时分及分段用途。 */
@ComponentV2
export struct MessageTimestamp {
  @Param timestamp: number = 0
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Text(formatChatTimestamp(this.timestamp, Date.now(), this.ui.language)).fontSize(11).lineHeight(19)
      .direction(this.ui.language === 'ar' ? Direction.Rtl : Direction.Ltr)
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .fontColor($r('app.color.os_text_tertiary'))
      .padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(8) })
      .width('100%').textAlign(TextAlign.Center)
  }
}
