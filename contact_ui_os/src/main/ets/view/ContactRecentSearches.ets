import { LengthMetrics } from '@kit.ArkUI'
import { OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'

@ComponentV2
export struct ContactRecentSearches {
  @Param terms: string[] = []
  @Event onSelect: (term: string) => void = () => {}
  @Event onRemove: (term: string) => void = () => {}
  @Event onClear: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    if (this.terms.length > 0) {
      List() {
        ListItem() {
          Row() {
            Text($r('app.string.os_recent')).fontSize(14).fontColor($r('app.color.os_text_secondary')).layoutWeight(1)
            Button({ type: ButtonType.Circle }) {
              OsIcon({ source: $r('app.media.os_delete'), iconSize: 20, tint: $r('app.color.os_text_tertiary') })
            }.width(40).height(40).padding(0).backgroundColor(Color.Transparent)
              .accessibilityText($r('app.string.os_clear_verification')).onClick(() => this.onClear())
          }.height(40).width('100%').direction(this.ui.direction)
        }
        ForEach(this.terms, (term: string) => {
          ListItem() {
            Row({ space: 8 }) {
              Text(term).fontSize(16).fontColor($r('app.color.os_text_primary')).layoutWeight(1)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Start)
                .height(48).onClick(() => this.onSelect(term))
              Button({ type: ButtonType.Circle }) {
                OsIcon({ source: $r('app.media.os_close'), iconSize: 16, tint: $r('app.color.os_text_tertiary') })
              }.width(40).height(40).backgroundColor(Color.Transparent)
                .accessibilityText($r('app.string.os_remove')).onClick(() => this.onRemove(term))
            }.height(48).width('100%').direction(this.ui.direction)
          }
        }, (term: string) => term)
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
    }
  }
}
