import { OsWindowSurface } from '../state/OsWindowSurface'

/** 资料背景随所属页面转场；与窗口状态栏取同一张图、同一坐标。 */
@ComponentV2
export struct OsProfileBackground {
  @Param scrolling: boolean = false
  @Param scrollOffset: number = 0
  @Param surfaceColor: ResourceColor = $r('app.color.os_background')
  @Local surface: OsWindowSurface = OsWindowSurface.shared
  build() {
    Stack({ alignContent: Alignment.Top }) {
      Image(this.scrolling ? $r('app.media.os_settings_background') : $r('app.media.os_profile_background'))
        .width('100%').height(this.scrolling ? OsWindowSurface.SETTINGS_BACKGROUND_HEIGHT : 280).objectFit(ImageFit.Fill)
        .translate({ y: -this.surface.topInset - (this.scrolling ? this.scrollOffset : 0) }).draggable(false)
    }.width('100%').height('100%').clip(true).backgroundColor(this.surfaceColor)
      .hitTestBehavior(HitTestMode.None)
  }
}
