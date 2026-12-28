import { ColorMetrics } from '@kit.ArkUI'
import { drawing } from '@kit.ArkGraphics2D'
import { OsUiState } from '../state/OsUiState'
import { OsIconGlyphs } from '../config/OsIconGlyphs'

@ComponentV2
export struct OsIcon {
  @Require @Param source: Resource
  @Param iconSize: number = 20
  @Param tint: ResourceColor = $r('app.color.os_text_primary')
  @Local ui: OsUiState = OsUiState.shared

  private colorFilter(tint: ResourceColor, _revision: number): drawing.ColorFilter {
    const color = ColorMetrics.resourceColor(tint)
    // 保留 SVG 的透明区域和描边，避免 fillColor 把空心轮廓填成实心。
    return drawing.ColorFilter.createBlendModeColorFilter({
      alpha: color.alpha, red: color.red, green: color.green, blue: color.blue
    }, drawing.BlendMode.SRC_IN)
  }
  private mirrored(): boolean {
    return this.ui.direction === Direction.Rtl && OsIconGlyphs.mirrorsInRtl(this.source)
  }
  build() {
    if (OsIconGlyphs.usesFillColor(this.source)) {
      Image(this.source)
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .fillColor(this.tint)
        .scale({ x: this.mirrored() ? -1 : 1, y: 1 })
        .draggable(false)
    } else {
      Image(this.source)
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .colorFilter(this.colorFilter(this.tint, this.ui.revision))
        .scale({ x: this.mirrored() ? -1 : 1, y: 1 })
        .draggable(false)
    }
  }
}
