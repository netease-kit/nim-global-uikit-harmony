import { LengthMetrics } from '@kit.ArkUI'
import { OsUiState } from '@nimkit-overseas/chat_core_os'

/** 仅展示删除确认；原生 Sheet 管理进出场、遮罩、返回与手势安全区。 */
@ComponentV2
export struct ConversationDeleteSheet {
  @Param name: string = ''
  @Event onConfirm: () => void = () => {}
  @Event onCancel: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared

  build() {
    Column() {
      Text($r('app.string.os_delete_chat_title'))
        .fontSize(16).fontWeight(FontWeight.Medium).lineHeight(22)
        .fontColor($r('app.color.os_text_primary')).textAlign(TextAlign.Center)
      Text($r('app.string.os_delete_chat_message', this.name))
        .fontSize(15).lineHeight(23).fontColor($r('app.color.os_text_primary'))
        .textAlign(TextAlign.Center).width('100%').margin({ top: 12, bottom: 24 })
      Button($r('app.string.os_delete'), { type: ButtonType.Capsule })
        .id('conversation-delete-confirm').width('100%').height(40)
        .fontSize(16).fontWeight(FontWeight.Normal).fontColor($r('app.color.os_danger'))
        .backgroundColor($r('app.color.os_surface'))
        .onClick(() => this.onConfirm())
      Button($r('app.string.os_cancel'), { type: ButtonType.Capsule })
        .id('conversation-delete-cancel').width('100%').height(40).margin({ top: 16 })
        .fontSize(16).fontWeight(FontWeight.Normal).fontColor($r('app.color.os_text_primary'))
        .backgroundColor($r('app.color.os_surface'))
        .onClick(() => this.onCancel())
    }.direction(this.ui.direction).width('100%')
      .padding({ top: LengthMetrics.vp(40), bottom: LengthMetrics.vp(24),
        start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      .backgroundColor($r('app.color.os_background'))
  }
}
