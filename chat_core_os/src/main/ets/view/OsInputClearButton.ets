import { OsIcon } from './OsIcon'

/** 输入框右侧一键清空按钮；空值时置灰但仍保留位置。 */
@ComponentV2
export struct OsInputClearButton {
  @Param active: boolean = true
  @Event onClear: () => void = () => {}

  build() {
    Button({ type: ButtonType.Circle }) {
      Stack() {
        OsIcon({ source: $r('app.media.os_close'), iconSize: 10, tint: $r('app.color.os_on_avatar') })
      }.width(14).height(14).borderRadius(7).backgroundColor($r('app.color.os_text_tertiary'))
    }.width(30).height(30).backgroundColor(Color.Transparent).focusOnTouch(false)
      .enabled(this.active).opacity(this.active ? 1 : 0.35)
      .accessibilityText($r('app.string.os_clear_input'))
      .onClick(() => this.onClear())
  }
}
