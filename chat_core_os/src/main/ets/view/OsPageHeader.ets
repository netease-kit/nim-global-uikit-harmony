import { LengthMetrics } from '@kit.ArkUI'
import { OsMetrics } from '../config/OsMetrics'
import { OsUiState } from '../state/OsUiState'
import { OsIcon } from './OsIcon'

@ComponentV2
export struct OsPageHeader {
  @Param titleInset: number = OsMetrics.pageInset
  @Param titleColor: ResourceColor = $r('app.color.os_text_primary')
  @Param title: ResourceStr = ''
  @Param actionIcon: Resource = $r('app.media.os_more')
  @Param actionLabel: Resource = $r('app.string.os_search')
  @Param showBrand: boolean = false
  @Param showAction: boolean = true
  @Event onAction: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Row({ space: 12 }) {
      if (this.showBrand) {
        Image($r('app.media.os_brand_logo')).width(48).height(40).objectFit(ImageFit.Contain)
      }
      Text(this.title)
        .direction(this.ui.direction).textAlign(TextAlign.Start)
        .fontSize(OsMetrics.titleFont).fontWeight(600)
        .fontColor(this.titleColor)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (this.showAction) {
        Button({ type: ButtonType.Circle }) {
          OsIcon({ source: this.actionIcon, iconSize: 24, tint: this.titleColor })
        }
        .width(40).height(40).backgroundColor(Color.Transparent)
        .accessibilityText(this.actionLabel)
        .onClick(() => this.onAction())
      }
    }
    .direction(this.ui.direction)
    .width('100%').height(OsMetrics.headerHeight)
    .padding({ start: LengthMetrics.vp(this.titleInset), end: LengthMetrics.vp(OsMetrics.pageInset) })
  }
}
