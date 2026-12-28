import { LengthMetrics } from '@kit.ArkUI'
import { V2NIMFriend, V2NIMUser, V2NIMTeam } from '@nimsdk/base'
import { ChatCore, OsIcon, OsMetrics, OsUiState, OsEmpty, OsEdgeGlass, OsSearchField } from '@nimkit-overseas/chat_core_os'
import { ConversationMentions } from '../state/ConversationMentions'
import { OsActiveChat } from '@nimkit-overseas/chat_core_os'
import { ConversationModel } from '../model/ConversationModel'
import { ConversationRow } from './ConversationRow'
import { ConversationDataSource } from '../model/ConversationDataSource'
import { ConversationSearchHistory } from './ConversationSearchHistory'
import { ConversationSearchView } from './ConversationSearchView'

@ComponentV2
export struct ConversationListPage {
  @Param conversations: ConversationModel[] = []
  @Param loading: boolean = false
  @Param failed: boolean = false
  @Param searchText: string = ''
  @Param searchOpen: boolean = false
  @Param contentBottom: number = OsMetrics.contentBottom
  @Param onlineConversationIds: string[] = []
  @Param offlineConversationIds: string[] = []
  @Event onObservePresence: (model: ConversationModel) => void = () => {}
  @Param unreadCount: number = 0
  @Param friends: V2NIMFriend[] = []
  @Param users: V2NIMUser[] = []
  @Param teams: V2NIMTeam[] = []
  @Event onSearch: (value: string) => void = () => {}
  @Event onNewChat: () => void = () => {}
  @Event onAddFriend: () => void = () => {}
  @Event onJoinGroup: () => void = () => {}
  @Event onCreateDiscussion: () => void = () => {}
  @Event onCreateGroup: () => void = () => {}
  @Event onContact: (accountId: string) => void = () => {}
  @Event onTeam: (team: V2NIMTeam) => void = () => {}
  @Event onSearchOpenChange: (open: boolean) => void = () => {}
  @Event onOpen: (model: ConversationModel) => void = () => {}
  @Event onMute: (model: ConversationModel) => void = () => {}
  @Event onDelete: (model: ConversationModel) => void = () => {}
  @Event onPin: (model: ConversationModel) => void = () => {}
  @Event onLoadMore: () => void = () => {}
  @Event onRetry: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Local mentions: ConversationMentions = ConversationMentions.shared
  @Local activeChat: OsActiveChat = OsActiveChat.shared
  @Local menuOpen: boolean = false
  @Local recentTerms: string[] = []
  @Local visibleCount: number = 0
  private history: ConversationSearchHistory = new ConversationSearchHistory()
  private dataSource: ConversationDataSource = new ConversationDataSource()
  private rowsReady: boolean = false
  private scroller: ListScroller = new ListScroller()
  @Local headerHeight: number = 124

  aboutToAppear(): void {
    this.refreshRows()
    this.restoreHistory()
  }
  private restoreHistory(): void {
    this.history.restore(getContext(this), ChatCore.appKey, ChatCore.sdk.loginService.getLoginUser())
    this.recentTerms = this.history.terms
  }
  @Monitor('conversations')
  refreshRows(): void {
    this.mentions.reconcile(this.conversations.map((model: ConversationModel) => model.conversation))
    this.visibleCount = this.conversations.length
    if (this.rowsReady) {
      // 置顶/取消置顶走数据源 MOVE，包在 animateTo 里让会话行滑动到位，避免整表重载的闪跳。
      this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseInOut }, () => {
        this.dataSource.update(this.conversations)
      })
    } else {
      this.rowsReady = true
      this.dataSource.update(this.conversations)
    }
  }
  @Monitor('activeChat.conversationId')
  private clearActiveMention(): void { if (this.activeChat.conversationId) { this.mentions.clear(this.activeChat.conversationId) } }
  private openSearch(): void {
    this.restoreHistory()
    this.onSearch('')
    this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseInOut }, () => this.onSearchOpenChange(true))
  }
  private closeSearch(): void {
    this.getUIContext().getFocusController().clearFocus()
    this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseInOut }, () => this.onSearchOpenChange(false))
  }
  @Monitor('searchOpen')
  onSearchVisibilityChanged(): void {
    if (this.searchOpen) { return }
    this.getUIContext().getFocusController().clearFocus()
    this.onSearch('')
  }
  private remember(value: string): void { this.history.remember(value); this.recentTerms = this.history.terms }
  private removeRecent(value: string): void { this.history.remove(value); this.recentTerms = this.history.terms }
  private retry(): void { this.onRetry() }
  private emptyTitle(): Resource {
    return this.failed ? $r('app.string.os_load_failed') : $r('app.string.os_empty_chats')
  }

  @Builder
  private menuItem(source: Resource, label: Resource, onPress: () => void,
    tint: ResourceColor = $r('app.color.os_text_primary')) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 6 }) {
        OsIcon({ source: source, iconSize: 32, tint })
        Text(label).fontSize(16).fontColor($r('app.color.os_text_primary'))
          .direction(this.ui.direction).textAlign(TextAlign.Start).layoutWeight(1).maxLines(1)
      }.direction(this.ui.direction).width('100%')
    }.width('100%').height(50).padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
      .backgroundColor(Color.Transparent).borderRadius(12)
      .onClick(() => {
        this.menuOpen = false
        onPress()
      })
  }
  @Builder
  private newChatMenu() {
    // 原生bindMenu每边包含4vp；四项内容192×214与外壳合成200×222。
    Column() {
      this.menuItem($r('app.media.os_conversation_menu_add_friend'), $r('app.string.os_add_friend'), () => this.onAddFriend())
      this.menuItem($r('app.media.os_conversation_menu_join_group'), $r('app.string.os_join_group'), () => this.onJoinGroup(), $r('app.color.os_profile_sign'))
      this.menuItem($r('app.media.os_conversation_menu_discussion_group'), $r('app.string.os_discussion_group'), () => this.onCreateDiscussion())
      this.menuItem($r('app.media.os_conversation_menu_advanced_group'), $r('app.string.os_new_group'), () => this.onCreateGroup())
    }.direction(this.ui.direction).width(192).padding({ top: 7, bottom: 7 })
      .backgroundColor($r('app.color.os_background')).borderRadius(16)
  }
  @Builder
  private header() {
    Row({ space: 12 }) {
      Text($r('app.string.os_chat_title')).fontSize(32).fontWeight(600)
        .fontColor($r('app.color.os_profile_sign')).direction(this.ui.direction).textAlign(TextAlign.Start)
        .layoutWeight(1).maxLines(1)
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: $r('app.media.os_plus'), iconSize: 24 })
      }.width(44).height(44).backgroundColor(Color.Transparent).accessibilityText($r('app.string.os_new_chat'))
        .onClick(() => { this.menuOpen = !this.menuOpen })
        .bindMenu(this.menuOpen, this.newChatMenu, {
          placement: this.ui.direction === Direction.Rtl ? Placement.BottomLeft : Placement.BottomRight,
          // 原生菜单回退定位会忽略offset；直接约束布局区域，双方向均与内容边界对齐。
          layoutRegionMargin: { left: 20, right: 20 },
          backgroundColor: $r('app.color.os_background'), borderRadius: 20,
          onDisappear: () => { this.menuOpen = false }
        })
    }.direction(this.ui.direction).height(OsMetrics.headerHeight).width('100%')
      .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(12) })
  }
  @Builder
  private searchEntry() {
    OsSearchField({ entryMode: true, placeholder: $r('app.string.os_search'), onOpen: () => this.openSearch() })
      .id('conversation-search-entry')
  }
  build() {
    Stack({ alignContent: Alignment.Top }) {
      Stack({ alignContent: Alignment.Top }) {
        if (this.visibleCount === 0) {
          OsEmpty({ title: this.emptyTitle(), loading: this.loading,
            retry: this.failed, onRetry: () => this.retry() }).width('100%').height('100%')
              .padding({ top: this.headerHeight, bottom: this.contentBottom })
        } else {
          List({ scroller: this.scroller }) {
            LazyForEach(this.dataSource, (model: ConversationModel) => {
              ConversationRow({ model: model, mentioned: this.mentions.ids.includes(model.conversation.conversationId), online: this.onlineConversationIds.includes(model.conversation.conversationId),
                offline: this.offlineConversationIds.includes(model.conversation.conversationId),
                onObservePresence: item => this.onObservePresence(item),
                onOpen: (item: ConversationModel) => this.onOpen(item),
                onMute: (item: ConversationModel) => { this.scroller.closeAllSwipeActions(); this.onMute(item) },
                onDelete: (item: ConversationModel) => { this.scroller.closeAllSwipeActions(); this.onDelete(item) },
                onPin: (item: ConversationModel) => { this.scroller.closeAllSwipeActions(); this.onPin(item) } })
            }, (model: ConversationModel) => model.conversation.conversationId)
          }.width('100%').height('100%').contentStartOffset(this.headerHeight)
            .contentEndOffset(this.contentBottom).scrollBar(BarState.Off).onReachEnd(() => this.onLoadMore())
        }
        Stack() {
          OsEdgeGlass().width('100%').height('100%')
          Column() {
            this.header()
            Row() { this.searchEntry() }.width('100%')
              .padding({ start: LengthMetrics.vp(OsMetrics.pageInset), end: LengthMetrics.vp(OsMetrics.pageInset), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(12) })
          }.width('100%').onAreaChange((_old: Area, area: Area) => {
            const height = Number(area.height)
            if (height > 0 && height !== this.headerHeight) { this.headerHeight = height }
          })
        }.width('100%').height(this.headerHeight)
      }.width('100%').height('100%')
        .opacity(this.searchOpen ? 0 : 1)
        .translate({ x: this.searchOpen ? (this.ui.direction === Direction.Rtl ? 24 : -24) : 0 })
        .hitTestBehavior(this.searchOpen ? HitTestMode.None : HitTestMode.Default)
        .accessibilityLevel(this.searchOpen ? 'no-hide-descendants' : 'auto')
      if (this.searchOpen) {
        ConversationSearchView({ value: this.searchText, friends: this.friends, users: this.users, teams: this.teams,
          recent: this.recentTerms, onChange: (value: string) => this.onSearch(value), onBack: () => this.closeSearch(),
          onRemember: (value: string) => this.remember(value),
          onRemoveRecent: (value: string) => this.removeRecent(value),
          onContact: (accountId: string) => this.onContact(accountId), onTeam: (team: V2NIMTeam) => this.onTeam(team) })
          .transition(TransitionEffect.translate({ x: this.ui.direction === Direction.Rtl ? -36 : 36 })
            .combine(TransitionEffect.OPACITY))
      }

    }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
  }
}
