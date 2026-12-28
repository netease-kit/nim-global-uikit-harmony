import { LengthMetrics } from '@kit.ArkUI'
import { OsGlassButton, OsUiState } from '@nimkit-overseas/chat_core_os'
import { ChatGlass } from './ChatGlass'

/** 辅助消息页的新导航层。内容在其下滚动，标题与真实来源信息独立排版。 */
@ComponentV2
export struct MessagePageHeader {
  @Param title: ResourceStr = ''
  @Param caption: ResourceStr = ''
  @Param material: boolean = true
  @Event onBack: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Stack() {
      if (this.material) { ChatGlass().width('100%').height(60) }
      Row({ space: 8 }) {
        OsGlassButton({ source: $r('app.media.os_chat_back'), label: $r('app.string.os_back'), onPress: () => this.onBack() })
        Column({ space: 2 }) {
          Text(this.title).fontSize(14).lineHeight(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').direction(this.ui.direction).textAlign(TextAlign.Start)
          if (this.caption) {
            Text(this.caption).fontSize(12).lineHeight(16).fontColor($r('app.color.os_text_secondary'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').direction(this.ui.direction).textAlign(TextAlign.Start)
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.direction(this.ui.direction).width('100%').height(60)
        .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
    }.width('100%').height(60)
  }
}
