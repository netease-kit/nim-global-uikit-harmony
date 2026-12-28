import { OsEdgeGlass } from './OsEdgeGlass'

/** 资料页只绘制覆盖材质，不重复增加系统避让或吞掉滚动/按钮事件。 */
@ComponentV2
export struct OsProfileChrome {
  build() {
    RelativeContainer() {
      OsEdgeGlass({ surfaceColor: $r('app.color.os_surface'), feather: true })
        .id('profile-top-material').width('100%').height(60)
        .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start },
          top: { anchor: '__container__', align: VerticalAlign.Top } })
      OsEdgeGlass({ bottom: true, surfaceColor: $r('app.color.os_surface'), feather: true })
        .id('profile-bottom-material').width('100%').height(12)
        .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start },
          bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
    }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
  }
}
