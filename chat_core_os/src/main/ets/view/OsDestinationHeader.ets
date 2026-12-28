import { LengthMetrics } from '@kit.ArkUI'
import { OsGlassButton } from './OsGlassButton'
import { OsUiState } from '../state/OsUiState'
@ComponentV2
export struct OsDestinationHeader {
  @Param title: ResourceStr = ''
  @Param actionText: ResourceStr = ''
  @Param actionIcon: Resource | undefined = undefined
  @Param actionEnabled: boolean = true
  @Param centered: boolean = false
  @Param titleSize: number = 14
  @Param glassAction: boolean = false
  @Param solidAction: boolean = false
  @Event onBack: () => void = () => {}
  @Event onAction: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Builder private controls() {
    Row({ space: 8 }) {
      OsGlassButton({ source: $r('app.media.os_chat_back'), label: $r('app.string.os_back'), onPress: () => this.onBack() })
      if (this.centered) { Blank().layoutWeight(1) }
      else { Text(this.title).fontSize(this.titleSize).fontWeight(FontWeight.Medium)
        .direction(this.ui.direction).textAlign(TextAlign.Start)
        .fontColor($r('app.color.os_text_primary')).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1) }
      if (this.actionText !== '' || this.actionIcon) {
        if (this.actionIcon) {
          OsGlassButton({ source: this.actionIcon, label: this.actionText,
            buttonEnabled: this.actionEnabled, onPress: () => this.onAction() })
        } else if (this.solidAction) {
          Button(this.actionText).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_link'))
            .height(44).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
            .borderRadius(22).backgroundColor(Color.Transparent).backgroundBlurStyle(BlurStyle.Thin)
            .linearGradient({ angle: 180, colors: [[$r('app.color.os_chat_nav_top'), 0], [$r('app.color.os_chat_nav_bottom'), 1]] })
            .border({ width: 1, color: $r('app.color.os_chat_nav_border'), radius: 22 })
            .enabled(this.actionEnabled).onClick(() => this.onAction())
        } else if (this.glassAction) {
          Button(this.actionText).fontSize(14).fontColor($r('app.color.os_link')).width(72).height(44).padding(0)
            .borderRadius(22).backgroundColor(Color.Transparent).backgroundBlurStyle(BlurStyle.Thin)
            .linearGradient({ angle: 180, colors: [[$r('app.color.os_chat_nav_top'), 0], [$r('app.color.os_chat_nav_bottom'), 1]] })
            .border({ width: 1, color: $r('app.color.os_chat_nav_border'), radius: 22 })
            .enabled(this.actionEnabled).onClick(() => this.onAction())
        } else {
          Button(this.actionText).fontSize(14).fontColor($r('app.color.os_link'))
            .height(44).padding({ start: LengthMetrics.vp(10), end: LengthMetrics.vp(10) })
            .backgroundColor(Color.Transparent).enabled(this.actionEnabled).onClick(() => this.onAction())
        }
      }
    }.direction(this.ui.direction).height(60).width('100%')
      .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
  }
  build() {
    Stack() {
      if (this.centered) {
        Text(this.title).fontSize(this.titleSize).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
          .direction(this.ui.direction).textAlign(TextAlign.Center).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%').padding({ start: LengthMetrics.vp(92), end: LengthMetrics.vp(92) }).hitTestBehavior(HitTestMode.None)
      }
      this.controls()
    }.height(60).width('100%')
  }
}
