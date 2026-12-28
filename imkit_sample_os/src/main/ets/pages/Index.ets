import { common } from '@kit.AbilityKit'
import { CommonModifier, ComponentContent, curves } from '@kit.ArkUI'
import { promptAction } from '@kit.ArkUI'
import { V2NIMTeam, V2NIMConversationType } from '@nimsdk/base'
import { ChatCore, ImLoginState, OsUiState, OsAppearance, OsWindowSurface, OsWindowSurfaceKind, OsMetrics, RouteNames } from '@nimkit-overseas/chat_core_os'
import { ConversationListPage, ConversationModel, ConversationState, ConversationDeleteSheet, ConversationMentions } from '@nimkit-overseas/conversation_ui_os'
import { ContactsPage, ContactState, ContactRouteParams, resolveContactOnline } from '@nimkit-overseas/contact_ui_os'
import { openChatDestination } from '@nimkit-overseas/message_ui_os'
import { AccountLoginPage, WelcomePage } from './LoginPages'
import { SettingsPage } from './SettingsPages'
import { SessionState } from '../auth/SessionState'
import { ApplicationState } from '../state/ApplicationState'
import { MainTabLabelParams, MainTabVisualState, mainTabLabelBuilder } from '../view/MainTabLabel'
import { WindowAppearance } from '../view/WindowAppearance'

@Entry
@ComponentV2
struct Index {
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local ui: OsUiState = OsUiState.shared
  @Local surface: OsWindowSurface = OsWindowSurface.shared
  @Local windowAppearance: WindowAppearance = WindowAppearance.shared
  @Local session: SessionState = SessionState.shared
  @Local login: ImLoginState = ChatCore.loginState
  @Local application: ApplicationState = ApplicationState.shared
  private tabsController: TabsController = new TabsController()
  private tabVisual: MainTabVisualState = new MainTabVisualState()
  private chatTabLabel: ComponentContent<MainTabLabelParams> = new ComponentContent(this.getUIContext(),
    wrapBuilder(mainTabLabelBuilder), new MainTabLabelParams(this.tabVisual, 0,
      $r('app.media.os_tab_chat'), $r('app.string.os_chats')))
  private contactsTabLabel: ComponentContent<MainTabLabelParams> = new ComponentContent(this.getUIContext(),
    wrapBuilder(mainTabLabelBuilder), new MainTabLabelParams(this.tabVisual, 1,
      $r('app.media.os_tab_contacts'), $r('app.string.os_contacts')))
  private settingsTabLabel: ComponentContent<MainTabLabelParams> = new ComponentContent(this.getUIContext(),
    wrapBuilder(mainTabLabelBuilder), new MainTabLabelParams(this.tabVisual, 2,
      $r('app.media.os_tab_settings'), $r('app.string.os_settings')))
  @Local widthVp: number = 375
  @Local tabViewportWidth: number = 375
  @Local tabViewportHeight: number = 0
  @Local conversations: ConversationState = ConversationState.shared
  @Local contacts: ContactState = ContactState.shared
  @Local conversationSearchOpen: boolean = false
  @Local showLogin: boolean = false
  @Local deleteSheetOpen: boolean = false
  @Local deleteTarget: ConversationModel | undefined = undefined
  @Local deleteName: string = ''
  @Computed get tabBarHidden(): boolean { return this.conversationSearchOpen || this.windowAppearance.keyboard }
  /** Tabs保有切页/手势控制，背景仅一枚原生弹簧位移胶囊。 */
  private hiddenTabBarStyle: CommonModifier = new CommonModifier().visibility(Visibility.Hidden)
  private tabBarStyle: CommonModifier = new CommonModifier().visibility(Visibility.Visible).padding(4).borderRadius(30).clip(true)
    .border({ width: 0.75, color: $r('app.color.os_tab_glass_border') })
    .shadow({ radius: 10, color: $r('app.color.os_shadow'), offsetY: 2 })

  aboutToAppear(): void { this.session.restore(getContext(this) as common.Context) }

  onPageShow(): void { WindowAppearance.show() }
  onPageHide(): void { WindowAppearance.hide() }

  aboutToDisappear(): void {
    WindowAppearance.hide()
    this.chatTabLabel.dispose()
    this.contactsTabLabel.dispose()
    this.settingsTabLabel.dispose()
  }

  @Monitor('surface.kind', 'surface.baseColor', 'surface.bottomColor', 'surface.modalMask')
  onWindowSurfaceChanged(): void { WindowAppearance.apply() }

  @Monitor('deleteSheetOpen')
  onDeleteSheetChanged(): void {
    WindowAppearance.setModalMask(this.deleteSheetOpen ? $r('app.color.os_conversation_delete_mask') : undefined)
  }

  @Monitor('ui.revision')
  onTabConfigurationChange(): void {
    WindowAppearance.apply()
    this.chatTabLabel.updateConfiguration()
    this.contactsTabLabel.updateConfiguration()
    this.settingsTabLabel.updateConfiguration()
  }

  onBackPress(): boolean {
    if (this.pathStack.size() === 0 && this.conversationSearchOpen) {
      this.getUIContext().getFocusController().clearFocus()
      this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseInOut }, () => { this.conversationSearchOpen = false })
      return true
    }
    return false
  }

  @Monitor('session.ready', 'application.pendingConversationId', 'application.pendingSessionId')
  onSessionReady(): void {
    console.info('NovaChatIndex', 'sessionReady', this.session.ready, this.session.busy)
    if (!this.session.ready) {
      this.dismissDeleteConversation()
      this.surface.reset()
      ConversationMentions.shared.detach()
      this.conversations.detach()
      ContactState.shared.detach()
      this.conversationSearchOpen = false
      this.pathStack.clear()
      return
    }
    this.showLogin = false
    ConversationMentions.shared.attach(getContext(this))
    this.conversations.attach()
    ContactState.shared.attach()
    if (this.application.pendingAccountId && this.application.pendingAccountId !== this.session.accountId) {
      this.application.pendingConversationId = ''
      this.application.pendingSessionId = ''
      this.application.pendingSessionType = ''
      this.application.pendingAccountId = ''
      return
    }
    if (this.application.pendingSessionId) {
      const targetId = this.application.pendingSessionId
      const type = this.application.pendingSessionType
      this.application.pendingSessionId = ''
      this.application.pendingSessionType = ''
      this.application.pendingConversationId = type === 'team' ?
        ChatCore.sdk.conversationIdUtil.teamConversationId(targetId) :
        ChatCore.sdk.conversationIdUtil.p2pConversationId(targetId)
    }
    if (this.application.pendingConversationId) {
      const id = this.application.pendingConversationId
      this.application.pendingConversationId = ''
      this.tabsController.changeIndex(0)
      openChatDestination(this.pathStack, id, '')
    }
  }

  @Monitor('login.kicked')
  onKicked(): void {
    if (this.login.kicked) {
      this.session.invalidate(getContext(this) as common.Context)
      this.pathStack.clear()
    }
  }

  private presenceAccount: string = ''
  private presenceGeneration: number = 0
  private presenceAttempts: Map<string, number> = new Map()
  private presencePending: Set<string> = new Set()
  @Computed get onlineConversationIds(): string[] {
    return this.conversations.items.filter(model => model.conversation.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P &&
      resolveContactOnline(this.contacts.userStatuses, ChatCore.sdk.conversationIdUtil.parseConversationTargetId(model.conversation.conversationId)) === true)
      .map(model => model.conversation.conversationId)
  }
  @Computed get offlineConversationIds(): string[] {
    return this.conversations.items.filter(model => model.conversation.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P &&
      resolveContactOnline(this.contacts.userStatuses, ChatCore.sdk.conversationIdUtil.parseConversationTargetId(model.conversation.conversationId)) === false)
      .map(model => model.conversation.conversationId)
  }
  private observeConversationPresence(model: ConversationModel): void {
    if (this.presenceAccount !== this.contacts.currentAccountId) {
      this.presenceAccount = this.contacts.currentAccountId
      this.presenceAttempts.clear()
      this.presencePending.clear()
      this.presenceGeneration++
    }
    if (!this.presenceAccount || model.conversation.type !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P) { return }
    const accountId = ChatCore.sdk.conversationIdUtil.parseConversationTargetId(model.conversation.conversationId)
    if (!accountId || accountId === this.presenceAccount || this.presencePending.has(accountId) ||
      resolveContactOnline(this.contacts.userStatuses, accountId) !== undefined) { return }
    const now = Date.now()
    const attempted = this.presenceAttempts.get(accountId)
    if (attempted !== undefined && now - attempted < 30000) { return }
    this.presenceAttempts.set(accountId, now)
    this.presencePending.add(accountId)
    const generation = this.presenceGeneration
    this.contacts.onObservePresence(accountId).catch(() => {}).finally(() => {
      if (generation === this.presenceGeneration) { this.presencePending.delete(accountId) }
    })
  }

  private action(operation: Promise<void>): void {
    operation.catch(() => promptAction.showToast({
      message: getContext(this).resourceManager.getStringSync($r('app.string.os_action_failed').id) }))
  }

  private deleteConversation(model: ConversationModel): void {
    if (this.deleteSheetOpen) { return }
    this.deleteTarget = model
    model.selected = true
    // 关闭时先消费业务目标；退出动画结束前保留文案，避免姓名变空闪动。
    this.deleteName = model.conversation.name || model.conversation.conversationId
    this.deleteSheetOpen = true
  }

  private dismissDeleteConversation(): void {
    this.deleteSheetOpen = false
    if (this.deleteTarget) { this.deleteTarget.selected = false }
    this.deleteTarget = undefined
  }

  private confirmDeleteConversation(): void {
    const target = this.deleteTarget
    if (!this.deleteSheetOpen || !target) { return }
    this.dismissDeleteConversation()
    this.action(this.conversations.remove(target))
  }

  @Builder
  private deleteConfirmation() {
    ConversationDeleteSheet({ name: this.deleteName,
      onConfirm: () => this.confirmDeleteConversation(), onCancel: () => this.dismissDeleteConversation() })
  }

  @Builder
  private chatsContent() {
    ConversationListPage({ conversations: this.conversations.items,
      loading: this.conversations.loading,
      failed: this.conversations.failed, searchText: this.conversations.searchText,
      contentBottom: this.tabBarHidden ? 12 : OsMetrics.contentBottom,
      searchOpen: this.conversationSearchOpen, unreadCount: this.conversations.unreadCount,
      onlineConversationIds: this.onlineConversationIds, offlineConversationIds: this.offlineConversationIds, onObservePresence: model => this.observeConversationPresence(model),
      friends: this.contacts.friends, users: this.contacts.users, teams: this.contacts.teams,
      onSearchOpenChange: (open: boolean) => { this.conversationSearchOpen = open },
      onSearch: (value: string) => { this.conversations.setSearch(value) },
      onPin: (model: ConversationModel) => this.action(this.conversations.pin(model)),
      onMute: (model: ConversationModel) => this.action(this.conversations.mute(model)),
      onDelete: (model: ConversationModel) => this.deleteConversation(model),
      onRetry: () => this.conversations.refresh(), onLoadMore: () => this.conversations.loadMore(),
      onNewChat: () => this.pathStack.pushPath({ name: RouteNames.FORWARD_SELECT, param: 'new_chat' }),
      onAddFriend: () => this.pathStack.pushPath({ name: RouteNames.ADD_FRIEND }),
      onJoinGroup: () => this.pathStack.pushPath({ name: RouteNames.SEARCH_GROUP }),
      onCreateDiscussion: () => this.pathStack.pushPath({ name: RouteNames.CREATE_DISCUSSION }),
      onCreateGroup: () => this.pathStack.pushPath({ name: RouteNames.CREATE_GROUP }),
      onContact: (accountId: string) => this.pathStack.pushPath({ name: RouteNames.CONTACT_INFO,
        param: new ContactRouteParams(accountId) }),
      onTeam: (team: V2NIMTeam) => this.pathStack.pushPath({ name: RouteNames.GROUP_INFO,
        param: new ContactRouteParams('', team.teamId) }),
      onOpen: (model: ConversationModel) => openChatDestination(this.pathStack, model.conversation.conversationId, '') })
  }

  private selectTab(index: number): void {
    if (index === 0 && this.session.ready) { this.conversations.refreshTeamAvatars() }
    if (this.tabVisual.selectedIndex === index) { return }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.42, 0.82) }, () => {
      this.tabVisual.selectedIndex = index
    })
  }

  @Builder
  private tabSelectionBackground() {
    // 单个叶节点，不铺全屏蒙层；multiply/screen保留原生标签的前景颜色。
    Row() {}.width((this.tabViewportWidth * 0.92 - 8) / 3).height(52).borderRadius(26)
      .backgroundColor($r('app.color.os_tab_selection'))
      .blendMode(this.ui.appearance === OsAppearance.Dark ? BlendMode.SCREEN : BlendMode.MULTIPLY)
      .position({ x: this.tabViewportWidth * 0.04 + 4, y: this.tabViewportHeight - 56 })
      .translate({ x: (this.ui.direction === Direction.Rtl ? 2 - this.tabVisual.selectedIndex :
        this.tabVisual.selectedIndex) * (this.tabViewportWidth * 0.92 - 8) / 3 })
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }

  @Builder
  private mainContent() {
    Stack() {
      Tabs({ barPosition: BarPosition.End, controller: this.tabsController, barModifier: this.tabBarHidden ? this.hiddenTabBarStyle : this.tabBarStyle }) {
        TabContent() {
          this.chatsContent()
        }.tabBar(SubTabBarStyle.of(this.chatTabLabel).selectedMode(SelectedMode.BOARD)
          .indicator({ color: Color.Transparent }).board({ borderRadius: 26 }).padding(0))
        TabContent() {
          ContactsPage({ pathStack: this.pathStack, contentBottom: this.tabBarHidden ? 12 : OsMetrics.contentBottom })
        }.tabBar(SubTabBarStyle.of(this.contactsTabLabel).selectedMode(SelectedMode.BOARD)
          .indicator({ color: Color.Transparent }).board({ borderRadius: 26 }).padding(0))
        TabContent() {
          SettingsPage({ pathStack: this.pathStack })
        }.tabBar(SubTabBarStyle.of(this.settingsTabLabel).selectedMode(SelectedMode.BOARD)
          .indicator({ color: Color.Transparent }).board({ borderRadius: 26 }).padding(0))
      }
        .barPosition(BarPosition.End)
        .barHeight(this.tabBarHidden ? 0 : OsMetrics.navHeight)
        .barWidth('92%')
        .barMode(BarMode.Fixed)
        .barOverlap(true)
        // overlap会默认使用厚材质；后设置原生薄材质，同时保留模糊与透色。
        .barBackgroundBlurStyle(BlurStyle.Thin)
        .barBackgroundColor(Color.Transparent)
        .scrollable(!this.tabBarHidden)
        .onAppear(() => { this.tabVisual.selectedIndex = 0 })
        // 索引和手势只由Tabs维护；动画启动时让背景与页面同时移动。
        .onAnimationStart((_index: number, target: number) => this.selectTab(target))
        .onChange((index: number) => this.selectTab(index))
        .animationDuration(360)
        .animationMode(AnimationMode.ACTION_FIRST)
        .backgroundColor($r('app.color.os_background'))
        .direction(this.ui.direction)
        .width('100%').height('100%')
      if (!this.tabBarHidden && this.tabViewportHeight > 60) { this.tabSelectionBackground() }
    }.width('100%').height('100%').onAreaChange((_old: Area, area: Area) => {
      const width = Number(area.width)
      const height = Number(area.height)
      if (width > 0 && width !== this.tabViewportWidth) { this.tabViewportWidth = width }
      if (height > 0 && height !== this.tabViewportHeight) { this.tabViewportHeight = height }
    })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      if (this.surface.kind === OsWindowSurfaceKind.Profile) {
        Image(this.surface.scrollingProfile ? $r('app.media.os_settings_background') : $r('app.media.os_profile_background'))
          .width('100%').height(this.surface.scrollingProfile ? OsWindowSurface.SETTINGS_BACKGROUND_HEIGHT : 280).objectFit(ImageFit.Fill)
          .translate({ y: -this.surface.profileScrollOffset })
          .hitTestBehavior(HitTestMode.None)
      }
      Navigation(this.pathStack) {
        Column() {
          if (this.session.ready) { this.mainContent() }
          else if (this.session.busy) {
            Column() { LoadingProgress().width(36).height(36) }
              .width('100%').height('100%').justifyContent(FlexAlign.Center)
          } else if (this.session.failed || this.showLogin) {
            AccountLoginPage()
          } else {
            WelcomePage({ onStart: () => { this.showLogin = true } })
          }
        }.width('100%').height('100%').onAreaChange(() => WindowAppearance.contentLayoutChanged())
      }.hideTitleBar(true).width('100%').height('100%')
        .onNavBarStateChange((visible: boolean) => { if (visible && this.session.ready) { this.conversations.refreshTeamAvatars() } })
        .padding({ top: this.windowAppearance.top,
          bottom: this.windowAppearance.keyboard ? 0 : this.windowAppearance.bottom })
        .mode(this.session.ready && this.widthVp >= 600 ?
          NavigationMode.Split : NavigationMode.Stack)
        .navBarWidthRange([280, 420]).minContentWidth(280)
        .direction(this.ui.direction).backgroundColor(Color.Transparent)
        .onAreaChange((_old: Area, area: Area) => {
          this.widthVp = Number(area.width)
          WindowAppearance.updateViewport(Number(area.height))
        })
      if (this.surface.kind === OsWindowSurfaceKind.Profile) {
        Row() {}.width('100%').height(this.windowAppearance.top).backgroundColor(this.surface.baseColor)
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.surface.kind !== OsWindowSurfaceKind.Media && !this.windowAppearance.keyboard) {
        Column() {
          Row() {}.width('100%').height(this.windowAppearance.bottom).backgroundColor(this.surface.bottomColor)
        }.width('100%').height('100%').justifyContent(FlexAlign.End).hitTestBehavior(HitTestMode.None)
      }
    }.width('100%').height('100%')
      .bindSheet($$this.deleteSheetOpen, this.deleteConfirmation, { height: SheetSize.FIT_CONTENT,
        preferType: SheetType.BOTTOM, dragBar: false, showClose: false,
        backgroundColor: $r('app.color.os_background'), maskColor: $r('app.color.os_conversation_delete_mask'),
        radius: { topLeft: 20, topRight: 20 },
        onDisappear: () => this.dismissDeleteConversation() })
      // 根背景延伸系统区域，内容安全边距只由Navigation装配一次；不延伸键盘区域。
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .backgroundColor(this.surface.kind === OsWindowSurfaceKind.Media || this.surface.kind === OsWindowSurfaceKind.MediaEditor ?
      $r('app.color.os_media_background') : this.surface.baseColor)
  }
}
