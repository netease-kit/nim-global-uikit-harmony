import { OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { ContactState } from '../state/ContactState'
import { TeamRuleSelection } from './TeamRuleSelection'

/** 每一行自行读取可观察选择；不把首次Builder的boolean快照作为勾选状态。 */
@ComponentV2
export struct TeamRuleChoice {
  @Param title: Resource = $r('app.string.os_all_members')
  @Param teamId: string = ''
  @Param field: string = ''
  @Param target: number = 0
  @Param @Require rules: TeamRuleSelection
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Event onSelect: () => void = () => {}
  @Computed get checked(): boolean { return this.rules.matches(this.field, this.target, this.state.team(this.teamId)) }
  private select(): void { if (!this.state.busy && !this.rules.pending && !this.checked) { this.onSelect() } }
  build() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        Text(this.title).fontSize(14).fontColor($r('app.color.os_text_primary')).layoutWeight(1)
          .direction(this.ui.direction).textAlign(TextAlign.Start).maxLines(2)
        Stack() {
          if (this.checked) { OsIcon({ source: $r('app.media.os_check'), iconSize: 14, tint: $r('app.color.os_on_selection') }) }
        }.width(22).height(22).borderRadius(11)
          .backgroundColor(this.checked ? $r('app.color.os_selection') : Color.Transparent)
          .border({ width: 1, color: this.checked ? $r('app.color.os_selection') : $r('app.color.os_border') })
      }.direction(this.ui.direction).width('100%').height(56)
    }.id(`group-rule-${this.field}-${this.target}`).width('100%').padding(0).borderRadius(0).backgroundColor(Color.Transparent)
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
      .accessibilityText(this.title).accessibilityChecked(this.checked).onClick(() => this.select())
  }
}
