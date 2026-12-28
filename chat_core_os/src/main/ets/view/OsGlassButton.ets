import { OsIcon } from './OsIcon'

/** 使用当前兼容API的原生材质，所有导航圆按钮共用。 */
@ComponentV2
export struct OsGlassButton {
  @Param source: Resource = $r('app.media.os_more')
  @Param label: ResourceStr = ''
  @Param iconSize: number = 24
  @Param buttonSize: number = 44
  @Param buttonEnabled: boolean = true
  @Event onPress: () => void = () => {}
  private accessibilityLabel(): string {
    const label = this.label
    return typeof label === 'string' ? label : getContext(this).resourceManager.getStringSync(label.id)
  }
  build() {
    Button({ type: ButtonType.Circle }) {
      OsIcon({ source: this.source, iconSize: this.iconSize, tint: $r('app.color.os_text_primary') })
    }.width(this.buttonSize).height(this.buttonSize).borderRadius(this.buttonSize / 2)
      .backgroundColor(Color.Transparent)
      .backgroundBlurStyle(BlurStyle.Thin)
      .linearGradient({ angle: 180, colors: [[$r('app.color.os_chat_nav_top'), 0], [$r('app.color.os_chat_nav_bottom'), 1]] })
      .border({ width: 1, color: $r('app.color.os_chat_nav_border'), radius: this.buttonSize / 2 })
      .focusOnTouch(false).enabled(this.buttonEnabled).accessibilityText(this.accessibilityLabel())
      .onClick(() => this.onPress())
  }
}
