/** 采样下层内容，实体端接系统栏主题色；文字和按钮置于独立前景。 */
@ComponentV2
export struct OsEdgeGlass {
  @Param surfaceColor: ResourceColor = $r('app.color.os_background')
  @Param bottom: boolean = false
  @Param feather: boolean = false
  @Builder private material(radius: number, opacity: number, height: number) {
    Column() {}.width('100%').height(height)
      .backgroundEffect({ radius: radius, saturation: 1.15, brightness: 1,
        color: $r('app.color.os_chat_glass_tint') }).opacity(opacity)
  }
  @Builder private transitionEdge() {
    // API17不支持渐变backdrop radius，以短原生材质带递减采样与透明度。
    ForEach(this.bottom ? [0, 8, 16, 24] : [24, 16, 8, 0], (radius: number) => {
      this.material(radius, radius / 32, 3)
    }, (radius: number): string => radius.toString())
  }
  build() {
    Stack() {
      if (this.feather) {
        Column() {
          if (this.bottom) { this.transitionEdge() }
          Column() {}.width('100%').layoutWeight(1)
            .backgroundEffect({ radius: 32, saturation: 1.15, brightness: 1,
              color: $r('app.color.os_chat_glass_tint') })
          if (!this.bottom) { this.transitionEdge() }
        }.width('100%').height('100%')
      } else {
        Column() {}.width('100%').height('100%')
          .backgroundEffect({ radius: 32, saturation: 1.15, brightness: 1,
            color: $r('app.color.os_chat_glass_tint') })
      }
      Column() {}.width('100%').height('100%')
        .linearGradient({ angle: this.bottom ? 0 : 180,
          colors: [[this.surfaceColor, 0], [$r('app.color.os_chat_glass_clear'), 1]] })
    }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
  }
}
