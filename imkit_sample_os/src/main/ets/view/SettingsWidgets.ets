import { LengthMetrics } from '@kit.ArkUI'
import { OsUiState, OsIcon } from '@nimkit-overseas/chat_core_os'

@Builder
function EmptySettingsContent() {}

/** 设置各页只组合原生控件；本组件只负责分区排版。 */
@ComponentV2
export struct SettingsSection {
  @BuilderParam content: () => void = EmptySettingsContent
  build() {
    Column() { this.content() }.width('100%').borderRadius(20)
      .backgroundColor($r('app.color.os_background')).clip(true)
  }
}

@ComponentV2
export struct SettingsLink {
  @Param title: ResourceStr = ''
  @Param detail: ResourceStr = ''
  @Param source: Resource = $r('app.media.os_settings')
  @Param destructive: boolean = false
  @Param linkEnabled: boolean = true
  @Event onPress: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        OsIcon({ source: this.source, iconSize: 20,
          tint: this.destructive ? $r('app.color.os_danger') : $r('app.color.os_text_primary') })
        Text(this.title).fontSize(14).maxLines(1).layoutWeight(1).textAlign(TextAlign.Start)
          .fontColor(this.destructive ? $r('app.color.os_danger') : $r('app.color.os_text_primary'))
        Text(this.detail).fontSize(12).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '34%' }).fontColor($r('app.color.os_text_tertiary'))
        OsIcon({ source: $r('app.media.os_chevron_end'), iconSize: 16, tint: $r('app.color.os_text_tertiary') })
      }.width('100%').height(56).direction(this.ui.direction)
        .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
    }.width('100%').height(56).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
      .borderRadius(0).backgroundColor(Color.Transparent).enabled(this.linkEnabled).onClick(() => this.onPress())
  }
}

@ComponentV2
export struct SettingsChoice {
  @Param title: ResourceStr = ''
  @Param group: string = ''
  @Param value: string = ''
  @Param selected: boolean = false
  @Event onChoose: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Row({ space: 12 }) {
      Text(this.title).fontSize(14).fontColor($r('app.color.os_text_primary')).layoutWeight(1)
        .textAlign(TextAlign.Start).onClick(() => this.onChoose())
      Radio({ value: this.value, group: this.group }).checked(this.selected).width(22).height(22)
        .radioStyle({ checkedBackgroundColor: $r('app.color.os_selection'),
          uncheckedBorderColor: $r('app.color.os_text_tertiary'), indicatorColor: $r('app.color.os_on_selection') })
        .onChange((checked: boolean) => { if (checked) { this.onChoose() } })
    }.direction(this.ui.direction).height(56).width('100%')
      .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
  }
}

@ComponentV2
export struct SettingsSwitch {
  @Param title: Resource = $r('app.string.os_notify_messages')
  @Param value: boolean = false
  @Param switchEnabled: boolean = true
  @Param blocked: boolean = false
  @Event onChange: (value: boolean) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Row({ space: 16 }) {
      Text(this.title).fontSize(14).fontColor($r('app.color.os_text_primary')).textAlign(TextAlign.Start).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.value }).selectedColor($r('app.color.os_selection'))
        .enabled(this.switchEnabled).focusable(!this.blocked)
        .hitTestBehavior(this.blocked ? HitTestMode.None : HitTestMode.Default).onChange((value: boolean) => {
          if (this.switchEnabled && !this.blocked && value !== this.value) { this.onChange(value) }
        })
    }.direction(this.ui.direction).width('100%').height(56)
      .hitTestBehavior(this.blocked ? HitTestMode.Block : HitTestMode.Default)
      .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
  }
}
