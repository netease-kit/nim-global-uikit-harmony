import { OsMetrics } from '../config/OsMetrics'
import { OsUiState } from '../state/OsUiState'
import { OsSearchSegments, osSearchSegments } from '../utils/OsPersonSearch'

/** 联系人、群成员、@及转发共用主/次命中文本，方向与颜色跟随应用资源。 */
@ComponentV2
export struct OsSearchName {
  @Param name: string = ''
  @Param query: string = ''
  @Param secondaryText: string = ''
  @Param fontSize: number = 16
  @Param lineHeight: number = 24
  @Local ui: OsUiState = OsUiState.shared
  @Computed get primary(): OsSearchSegments { return osSearchSegments(this.name, this.query) }
  @Computed get secondary(): OsSearchSegments { return osSearchSegments(this.secondaryText, this.query) }
  build() {
    Column({ space: 2 }) {
      Text() {
        Span(this.primary.startText)
        Span(this.primary.matchedText).fontColor($r('app.color.os_link'))
        Span(this.primary.endText)
      }.fontSize(this.fontSize).lineHeight(this.lineHeight).fontColor($r('app.color.os_text_primary'))
        .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.query.trim() && this.secondaryText) {
        Text() {
          Span(this.secondary.startText)
          Span(this.secondary.matchedText).fontColor($r('app.color.os_link'))
          Span(this.secondary.endText)
        }.fontSize(OsMetrics.captionFont).lineHeight(18).fontWeight(FontWeight.Normal).fontColor($r('app.color.os_text_tertiary'))
          .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }.direction(this.ui.direction).alignItems(HorizontalAlign.Start).width('100%')
  }
}
