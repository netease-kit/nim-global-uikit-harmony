import { OsMetrics } from '../config/OsMetrics'
@ComponentV2
export struct OsEmpty {
  @Param title: ResourceStr = ''
  @Param loading: boolean = false
  @Param retry: boolean = false
  @Event onRetry: () => void = () => {}
  build() {
    Column({ space: 16 }) {
      if (this.loading) {
        LoadingProgress().width(32).height(32).color($r('app.color.os_text_secondary'))
      } else {
        Text(this.title).fontSize(OsMetrics.secondaryFont).fontColor($r('app.color.os_text_tertiary'))
        if (this.retry) {
          Button($r('app.string.os_retry'))
            .fontColor($r('app.color.os_on_control')).backgroundColor($r('app.color.os_control'))
            .onClick(() => this.onRetry())
        }
      }
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
  }
}
