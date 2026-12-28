import { LengthMetrics } from '@kit.ArkUI'
import { OsMetrics } from '../config/OsMetrics'
import { OsUiState } from '../state/OsUiState'
import { OsIcon } from './OsIcon'

@ComponentV2
export struct OsSearchField {
  @Param value: string = ''
  @Param dismissKeyboardOnClear: boolean = false
  @Param glass: boolean = false
  @Param entryMode: boolean = false
  @Param inputId: string = ''
  @Param submitOnIcon: boolean = false
  @Param searching: boolean = false
  @Param placeholder: ResourceStr = $r('app.string.os_search')
  @Param placeholderTint: ResourceColor = $r('app.color.os_text_tertiary')
  @Event onChange: (value: string) => void = () => {}
  @Event onOpen: () => void = () => {}
  @Event onSubmit: () => void = () => {}
  private controller: TextInputController = new TextInputController()
  @Local ui: OsUiState = OsUiState.shared
  @Local inputValue: string = ''

  aboutToAppear(): void { this.inputValue = this.value }
  @Monitor('value')
  private syncExternalValue(): void {
    if (this.inputValue !== this.value) { this.inputValue = this.value }
  }
  private onInput(value: string): void {
    const changed = this.inputValue !== value
    this.inputValue = value
    // 原生程序性回填可能再次触发onChange；只有新编辑才向外发布搜索。
    if (changed) { this.onChange(value) }
  }
  private clearQuery(): void {
    this.inputValue = ''
    this.onChange('')
    if (this.dismissKeyboardOnClear) {
      this.controller.stopEditing()
      this.getUIContext().getFocusController().clearFocus()
    }
  }
  /** 入口与输入共用全部外壳、尺寸和文字资源，业务只提供文案及事件。 */
  @Builder private field() {
    Row({ space: 11 }) {
      if (this.submitOnIcon) {
        Button({ type: ButtonType.Normal }) {
          if (this.searching) { LoadingProgress().width(24).height(24) }
          else { OsIcon({ source: $r('app.media.os_search_field'), iconSize: 24, tint: $r('app.color.os_text_secondary') }) }
        }.id(`${this.inputId}-submit`).width(24).height(40).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.os_search')).enabled(!this.searching && this.inputValue.trim().length > 0)
          .onClick(() => this.onSubmit())
      } else {
        OsIcon({ source: $r('app.media.os_search_field'), iconSize: 24, tint: $r('app.color.os_text_secondary') })
      }
      if (this.entryMode) {
        Text(this.placeholder).fontSize(OsMetrics.secondaryFont).fontColor(this.placeholderTint)
          .direction(this.ui.direction).textAlign(TextAlign.Start).height(OsMetrics.searchHeight).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      } else {
        TextInput({ text: this.inputValue, placeholder: this.placeholder, controller: this.controller })
          .id(this.inputId).enableKeyboardOnFocus(true).enterKeyType(EnterKeyType.Search)
          .direction(this.ui.direction).textAlign(TextAlign.Start).fontSize(OsMetrics.secondaryFont)
          .fontColor($r('app.color.os_text_primary'))
          .placeholderColor(this.placeholderTint)
          .placeholderFont({ size: OsMetrics.secondaryFont, weight: FontWeight.Normal })
          .backgroundColor(Color.Transparent)
          .padding(0).height(OsMetrics.searchHeight).layoutWeight(1)
          .onChange((value: string) => this.onInput(value)).onSubmit(() => this.onSubmit())
        if (this.inputValue.length > 0) {
          Button({ type: ButtonType.Circle }) {
            Stack() {
              OsIcon({ source: $r('app.media.os_close'), iconSize: 10, tint: $r('app.color.os_on_avatar') })
            }.width(14).height(14).borderRadius(7).backgroundColor($r('app.color.os_text_tertiary'))
          }.id(this.inputId ? `${this.inputId}-clear` : 'os-search-clear')
            .width(24).height(32).backgroundColor(Color.Transparent).focusOnTouch(false)
            .accessibilityText($r('app.string.os_clear_search')).onClick(() => this.clearQuery())
        }
      }
    }
    .direction(this.ui.direction)
    .width('100%').height(OsMetrics.searchHeight)
    .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
    .backgroundColor(this.glass ? $r('app.color.os_glass_background') : $r('app.color.os_surface'))
    .backgroundBlurStyle(this.glass ? BlurStyle.Thin : BlurStyle.NONE).borderRadius(OsMetrics.corner)
  }
  build() {
    if (this.entryMode) {
      Button({ type: ButtonType.Normal }) { this.field() }
        .width('100%').height(OsMetrics.searchHeight).padding(0).borderRadius(OsMetrics.corner)
        .backgroundColor(Color.Transparent).onClick(() => this.onOpen())
    } else {
      this.field()
    }
  }
}
