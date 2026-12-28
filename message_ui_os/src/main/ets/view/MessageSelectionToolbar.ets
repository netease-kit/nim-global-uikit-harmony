import { OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { ChatSession, ForwardMode } from '../state/ChatSession'
import { MessageModel } from '../model/MessageModel'
import { canForward, canMergeForward } from '../logic/MessagePolicy'

/** 持续观察当前选择，禁用态与事件资格不依赖首次Builder参数。 */
@ComponentV2
export struct MessageSelectionToolbar {
  @Param @Require session: ChatSession
  @Param sdkReady: boolean = false
  @Event onForward: (models: MessageModel[], mode: ForwardMode) => void = () => {}
  @Event onDelete: (models: MessageModel[]) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Computed get forwardEnabled(): boolean {
    const selected = this.session.selected
    return this.sdkReady && this.session.inputAllowed && selected.length > 0 && selected.length <= 10 &&
      selected.every(model => canForward(model.message.messageType, model.recalled, model.forwardBlocked, model.customType))
  }
  @Computed get mergeEnabled(): boolean {
    const selected = this.session.selected
    return this.sdkReady && this.session.inputAllowed && selected.length > 0 && selected.length <= 100 &&
      selected.every(model => canMergeForward(model.message.messageType, model.recalled, model.forwardBlocked, model.merge?.depth ?? 0))
  }
  @Computed get deleteEnabled(): boolean { return this.sdkReady && this.session.selected.length > 0 }
  build() {
    Row() {
      Button({ type: ButtonType.Normal }) {
        OsIcon({ source: $r('app.media.os_selection_merge'), iconSize: 24, tint: $r('app.color.os_text_primary') })
      }.id('selection-merge').layoutWeight(1).height(64).padding(0).backgroundColor(Color.Transparent).borderRadius(0)
        .opacity(this.mergeEnabled ? 1 : 0.35).enabled(this.mergeEnabled).accessibilityText($r('app.string.os_msg_forward_merged'))
        .onClick(() => { if (this.mergeEnabled) { this.onForward(this.session.selected, ForwardMode.Merge) } })
      Button({ type: ButtonType.Normal }) {
        OsIcon({ source: $r('app.media.os_selection_forward'), iconSize: 24, tint: $r('app.color.os_text_primary') })
      }.id('selection-forward').layoutWeight(1).height(64).padding(0).backgroundColor(Color.Transparent).borderRadius(0)
        .opacity(this.forwardEnabled ? 1 : 0.35).enabled(this.forwardEnabled).accessibilityText($r('app.string.os_msg_forward_separately'))
        .onClick(() => { if (this.forwardEnabled) { this.onForward(this.session.selected, ForwardMode.Normal) } })
      Button({ type: ButtonType.Normal }) {
        OsIcon({ source: $r('app.media.os_selection_delete'), iconSize: 24, tint: $r('app.color.os_text_primary') })
      }.id('selection-delete').layoutWeight(1).height(64).padding(0).backgroundColor(Color.Transparent).borderRadius(0)
        .opacity(this.deleteEnabled ? 1 : 0.35).enabled(this.deleteEnabled).accessibilityText($r('app.string.os_delete'))
        .onClick(() => { if (this.deleteEnabled) { this.onDelete(this.session.selected) } })
    }.direction(this.ui.direction).width('100%').height(72).backgroundColor($r('app.color.os_surface'))
  }
}
