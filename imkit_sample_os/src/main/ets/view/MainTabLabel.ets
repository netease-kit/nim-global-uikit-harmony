import { OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { ConversationState } from '@nimkit-overseas/conversation_ui_os'
import { ContactState } from '@nimkit-overseas/contact_ui_os'

/** 仅驱动标签视觉；不作为 Tabs 的 index 数据源。 */
@ObservedV2
export class MainTabVisualState {
  @Trace selectedIndex: number = 0
}

export class MainTabLabelParams {
  visual: MainTabVisualState
  index: number
  icon: Resource
  title: Resource
  constructor(visual: MainTabVisualState, index: number, icon: Resource, title: Resource) {
    this.visual = visual; this.index = index; this.icon = icon; this.title = title
  }
}

@ComponentV2
struct MainTabLabel {
  @Require @Param params: MainTabLabelParams
  @Local ui: OsUiState = OsUiState.shared
  @Local conversations: ConversationState = ConversationState.shared
  @Local contacts: ContactState = ContactState.shared

  build() {
    Column({ space: 2 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          OsIcon({ source: this.params.icon, iconSize: this.params.index === 0 ? 26 : 24,
            tint: this.params.visual.selectedIndex === this.params.index ?
              $r('app.color.os_text_primary') : $r('app.color.os_text_tertiary') })
        }.width(28).height(28).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        if ((this.params.index === 0 && this.conversations.unreadCount > 0) ||
          (this.params.index === 1 && this.contacts.applicationUnreadCount > 0)) {
          Blank().width(8.5).height(8.5).borderRadius(5).backgroundColor($r('app.color.os_danger'))
            .border({ width: 1, color: $r('app.color.os_tab_background'), radius: 4 })
        }
      }.width(28).height(28)
      Text(this.params.title).fontSize(10).lineHeight(12).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor(this.params.visual.selectedIndex === this.params.index ?
          $r('app.color.os_text_primary') : $r('app.color.os_text_tertiary'))
        .fontWeight(this.params.visual.selectedIndex === this.params.index ? FontWeight.Medium : FontWeight.Regular)
    }.width('100%').height(52).justifyContent(FlexAlign.Center).direction(this.ui.direction)
  }
}

@Builder
export function mainTabLabelBuilder(params: MainTabLabelParams) {
  MainTabLabel({ params: params })
}
