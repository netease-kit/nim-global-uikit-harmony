import { LengthMetrics } from '@kit.ArkUI'
import { OsMetrics } from '../config/OsMetrics'
import { OsUiState } from '../state/OsUiState'
import { OsIcon } from './OsIcon'
@ComponentV2
export struct OsSettingRow {
  @Param title: ResourceStr = ''
  @Param detail: ResourceStr = ''
  @Param showChevron: boolean = true
  @Param destructive: boolean = false
  @Param contentInset: number = OsMetrics.pageInset
  @Event onPress: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Row({ space: 12 }) {
      Text(this.title).fontSize(14)
        .direction(this.ui.direction).textAlign(TextAlign.Start)
        .fontColor(this.destructive ? $r('app.color.os_danger') : $r('app.color.os_text_primary'))
        .maxLines(1).layoutWeight(1)
      Text(this.detail).fontSize(12).fontColor($r('app.color.os_text_tertiary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '45%' })
      if (this.showChevron) {
      OsIcon({ source: $r('app.media.os_chevron_end'), iconSize: 16, tint: $r('app.color.os_text_tertiary') })
      }
    }
    .direction(this.ui.direction).height(56).width('100%')
    .padding({ start: LengthMetrics.vp(this.contentInset), end: LengthMetrics.vp(this.contentInset) })
    .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
    .onClick(() => this.onPress())
  }
}
