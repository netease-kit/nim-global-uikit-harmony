import { resolveSavedContent } from '../view/SavedContent'
import { openLocatedChat } from '../navigation/MessageNavigation'
import { LengthMetrics } from '@kit.ArkUI'
import { V2NIMFriend, V2NIMTeam, V2NIMTeamType } from '@nimsdk/base'
import { ChatCore, OsDestinationHeader, OsSearchField, OsAvatar, OsIcon, OsInputClearButton, OsEmpty, OsUiState, osDisplayName, osAvatarName, osPersonSearch, OsPersonSearchResult, OsSearchName } from '@nimkit-overseas/chat_core_os'
import { MessageState, MessageConversation } from '../state/MessageState'
import { ChatSession, ForwardMode, ForwardRouteParams } from '../state/ChatSession'
import { ForwardAttempt } from '../state/ForwardAttempt'
import { MessageModel } from '../model/MessageModel'
import { MessagePageHeader } from '../view/MessagePageHeader'
import { ForwardSectionRow, ForwardTarget, forwardSectionRows, toggleForwardTarget } from '../view/ForwardPresentation'

@Builder
export function ForwardSelectPageBuilder() { ForwardSelectPage() }

/** 原生底部转发面板。只管理展示与提交生命周期，数据/转发契约沿原State。 */
@ComponentV2
export struct ForwardSelectPage {
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local session: ChatSession = new ChatSession('')
  @Local query: string = ''
  @Local note: string = ''
  @Local selected: ForwardTarget[] = []
  @Local mode: ForwardMode = ForwardMode.NewChat
  @Local messages: MessageModel[] = []
  @Local submitting: boolean = false
  @Local failed: boolean = false
  @Local sheetOpen: boolean = false
  @Local ready: boolean = false
  @Local category: number = 0
  @Local selectedPage: boolean = false
  @Local joinedTeams: V2NIMTeam[] = []
  private selectionPages: TabsController = new TabsController()
  private stack: NavPathStack = new NavPathStack()
  private active: boolean = false
  private closing: boolean = false
  private pageGeneration: number = 0
  private attempts: Map<string, ForwardAttempt> = new Map<string, ForwardAttempt>()

  // 索引只保留当前 SDK 原对象引用，稳定行在内部读取最新资料和查询。
  @Computed get friendById(): Map<string, V2NIMFriend> {
    const result = new Map<string, V2NIMFriend>()
    this.state.friends.forEach((item: V2NIMFriend): void => { result.set(item.accountId, item) })
    return result
  }
  @Computed get conversationById(): Map<string, MessageConversation> {
    const result = new Map<string, MessageConversation>()
    this.state.conversations.forEach((item: MessageConversation): void => { result.set(item.conversationId, item) })
    return result
  }
  private conversations(): MessageConversation[] {
    const query = this.query.trim().toLocaleLowerCase()
    return this.state.conversations.filter((item: MessageConversation): boolean =>
      !query || (item.name || item.conversationId).toLocaleLowerCase().includes(query))
  }
  private groupConversationId(team: V2NIMTeam): string {
    return team.teamType === V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER ?
      ChatCore.sdk.conversationIdUtil.superTeamConversationId(team.teamId) : ChatCore.sdk.conversationIdUtil.teamConversationId(team.teamId)
  }
  private targetKey(id: string, friend: boolean): string {
    return friend ? ChatCore.sdk.conversationIdUtil.p2pConversationId(id) : id
  }
  private teamForConversation(id: string): V2NIMTeam | undefined {
    return this.joinedTeams.find(team => this.groupConversationId(team) === id)
  }
  private async loadGroups(): Promise<void> {
    const generation = this.pageGeneration
    const account = this.state.accountId
    try {
      const teams = await ChatCore.sdk.teamService?.getJoinedTeamList() ?? []
      if (this.active && generation === this.pageGeneration && account === this.state.accountId) { this.joinedTeams = teams.filter(team => team.isValidTeam) }
    } catch (_) { /* 最近会话与好友仍可使用。 */ }
  }
  private toggleTarget(id: string, friend: boolean): void {
    if (this.submitting) { return }
    this.getUIContext().getFocusController().clearFocus()
    const target = new ForwardTarget(id, friend, this.targetKey(id, friend))
    const selected = this.mode === ForwardMode.NewChat ? (this.isSelected(id, friend) ? [] : [target]) : toggleForwardTarget(this.selected, target)
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => { this.selected = selected })
  }
  private dismissSheet(action: DismissSheetAction): void {
    if (this.selectedPage) { this.showSelected(false); return }
    action.dismiss()
  }
  private showSelected(show: boolean): void {
    this.selectedPage = show
    this.selectionPages.changeIndex(show ? 1 : 0)
  }
  private friends(): V2NIMFriend[] {
    return this.state.friends.filter((item: V2NIMFriend): boolean => this.friendSearch(item).matches)
  }
  private friendSearch(friend: V2NIMFriend): OsPersonSearchResult {
    return osPersonSearch(friend.accountId, this.query, friend.userProfile, friend, undefined, friend.accountId === this.state.accountId)
  }
  private targetSearch(id: string, friend: boolean): OsPersonSearchResult {
    if (friend) {
      const identity = this.friendById.get(id)
      return osPersonSearch(id, this.query, identity?.userProfile, identity, undefined, id === this.state.accountId)
    }
    const result = new OsPersonSearchResult()
    result.primaryText = this.conversationById.get(id)?.name || this.teamForConversation(id)?.name || id
    return result
  }
  private targetAvatar(id: string, friend: boolean): string {
    return friend ? this.friendById.get(id)?.userProfile?.avatar ?? '' : this.conversationById.get(id)?.avatar || this.teamForConversation(id)?.avatar || ''
  }
  private targetAvatarName(id: string, friend: boolean): string {
    if (friend) {
      const identity = this.friendById.get(id)
      return osAvatarName(id, identity?.userProfile, identity)
    }
    return this.conversationById.get(id)?.name || this.teamForConversation(id)?.name || ''
  }
  @Computed get friendRows(): ForwardSectionRow<V2NIMFriend>[] {
    return forwardSectionRows(this.friends(), (item: V2NIMFriend): string => osDisplayName(item.accountId, item.userProfile, item))
  }
  private isSelected(id: string, friend: boolean): boolean {
    const key = this.targetKey(id, friend)
    return this.selected.some((item: ForwardTarget): boolean => item.key === key)
  }
  private dismiss(): void {
    if (!this.active || this.closing) { return }
    this.closing = true; this.active = false; this.pageGeneration++; this.sheetOpen = false; this.attempts.clear()
    this.getUIContext().getFocusController().clearFocus()
    this.stack.pop()
  }
  private async submit(): Promise<void> {
    if (!this.active || this.closing || (this.mode !== ForwardMode.NewChat && !this.session.inputAllowed)) { return }
    if (this.selected.length === 0 || this.submitting) { return }
    const generation = this.pageGeneration
    const selected = this.selected.slice()
    const mode = this.mode
    const note = this.note
    const messages = this.messages.slice()
    const session = this.session
    this.submitting = true; this.failed = false
    try {
      if (mode === ForwardMode.NewChat) {
        const targetId = await this.state.startChat(selected[0].id, selected[0].friend)
        if (!this.active || generation !== this.pageGeneration) { return }
        if (!targetId) { this.failed = true; return }
        this.closing = true
        this.stack.pop()
        openLocatedChat(this.stack, targetId, '')
      } else {
        const completed = new Set<string>()
        for (const target of selected) {
          if (!this.active || generation !== this.pageGeneration) { return }
          try {
            const targetId = await this.state.startChat(target.id, target.friend)
            if (!this.active || generation !== this.pageGeneration) { return }
            const attempt = this.attempts.get(target.key) ?? new ForwardAttempt(() => this.active && generation === this.pageGeneration)
            this.attempts.set(target.key, attempt)
            if (targetId && await this.state.forwardMessages(session, messages, targetId, mode, note, attempt)) {
              // 成功一个即从已选名单移除一个，头像条随之逐个减少；失败的继续留在名单里。
              completed.add(target.key); this.attempts.delete(target.key)
              this.selected = this.selected.filter(item => item.key !== target.key)
            }
          } catch (_) { /* 失败目标保留勾选；成功目标从重试集合移除。 */ }
        }
        if (!this.active || generation !== this.pageGeneration) { return }
        if (completed.size === selected.length) {
          this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_forwarded') })
          session.endSelection(); this.closing = true; this.stack.pop()
        }
        else { this.selected = this.selected.filter(target => !completed.has(target.key)); this.failed = true }
      }
    } catch (error) {
      if (this.active && generation === this.pageGeneration) { this.failed = true }
    } finally {
      if (this.active && generation === this.pageGeneration) { this.submitting = false }
    }
  }
  @Builder private sectionTitle(label: ResourceStr) {
    Text(label).fontSize(12).fontColor($r('app.color.os_text_tertiary')).width('100%')
      .direction(this.ui.direction).textAlign(TextAlign.Start).height(32)
      .padding({ top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(4) })
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
  }
  @Builder private targetRow(id: string, friend: boolean) {
    Row({ space: 12 }) {
      Stack() {
        if (this.isSelected(id, friend)) {
          OsIcon({ source: $r('app.media.os_check'), iconSize: 14, tint: $r('app.color.os_on_selection') })
        }
      }.width(20).height(20).borderRadius(10)
        .border({ width: 1, color: this.isSelected(id, friend) ? $r('app.color.os_link') : $r('app.color.os_selection_border') })
        .backgroundColor(this.isSelected(id, friend) ? $r('app.color.os_link') : Color.Transparent)
      OsAvatar({ accountId: id, name: this.targetAvatarName(id, friend), avatar: this.targetAvatar(id, friend), avatarSize: 40 })
      Column() {
        OsSearchName({ name: this.targetSearch(id, friend).primaryText, query: this.query,
          secondaryText: this.targetSearch(id, friend).secondaryText, fontSize: 16 })
      }.height(64).justifyContent(FlexAlign.Center).layoutWeight(1)
        .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
    }.id(`forward-target-${friend ? 'friend' : 'conversation'}-${id}`)
      .direction(this.ui.direction).width('100%').height(64).enabled(!this.submitting)
      .onClick(() => this.toggleTarget(id, friend))
  }
  @Builder private targets(category: number) {
    if (this.conversations().length === 0 && this.friends().length === 0 && this.joinedTeams.length === 0) {
      OsEmpty({ title: this.state.targetFailed ? $r('app.string.os_load_failed') : $r('app.string.os_msg_no_targets'),
        loading: this.state.targetLoading, retry: this.state.targetFailed, onRetry: () => { this.state.loadForwardTargets() } })
        .layoutWeight(1).width('100%')
    } else {
      List() {
        if (category === 1) {
          ForEach(this.friendRows, (row: ForwardSectionRow<V2NIMFriend>) => {
          ListItem() {
            Column() {
              if (row.startsSection) { this.sectionTitle(row.section) }
              this.targetRow(row.item.accountId, true)
            }.width('100%')
          }
          }, (row: ForwardSectionRow<V2NIMFriend>): string => row.item.accountId)
        }
        if (category === 0) {
          ForEach(this.conversations(), (item: MessageConversation) => {
            ListItem() { this.targetRow(item.conversationId, false) }
          }, (item: MessageConversation): string => item.conversationId)
        }
        if (category === 2) {
          ForEach(this.joinedTeams.filter(team => !this.query.trim() || team.name.toLocaleLowerCase().includes(this.query.trim().toLocaleLowerCase())),
            (team: V2NIMTeam) => { ListItem() { this.targetRow(this.groupConversationId(team), false) } }, (team: V2NIMTeam): string => team.teamId)
        }
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off).contentEndOffset(8)
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
    }
  }
  @Builder private footer() {
    Column({ space: 10 }) {
      if (this.failed) {
        Text($r('app.string.os_msg_action_failed')).fontSize(12).fontColor($r('app.color.os_danger'))
      }
      if (this.mode !== ForwardMode.NewChat) {
        Row({ space: 4 }) {
          TextInput({ text: this.note, placeholder: $r('app.string.os_msg_forward_note') }).fontSize(14).maxLength(200)
            .id('forward-note-input').layoutWeight(1).height(44).enterKeyType(EnterKeyType.Done)
            .onSubmit(() => this.getUIContext().getFocusController().clearFocus())
            .padding({ top: 12, bottom: 12, left: 0, right: 4 })
            .backgroundColor(Color.Transparent).fontColor($r('app.color.os_text_primary'))
            .placeholderColor($r('app.color.os_text_tertiary'))
            .direction(this.ui.direction).textAlign(TextAlign.Start).borderRadius(0).barState(BarState.Off)
            .enabled(!this.submitting).onChange((value: string) => { this.note = value })
          OsInputClearButton({ active: this.note.length > 0 && !this.submitting, onClear: () => { this.note = '' } })
            .margin({ end: LengthMetrics.vp(4) })
        }.width('100%').direction(this.ui.direction)
          .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
      }
      Button(this.mode === ForwardMode.NewChat ? $r('app.string.os_msg_open') : $r('app.string.os_msg_send'))
        .id('forward-submit')
        .width('100%').height(40).borderRadius(20).fontSize(16).fontWeight(FontWeight.Normal)
        .backgroundColor(this.selected.length > 0 ? $r('app.color.os_bubble_outgoing') : $r('app.color.os_forward_disabled_background'))
        .fontColor($r('app.color.os_on_bubble_outgoing'))
        .enabled(this.selected.length > 0 && !this.submitting && (this.mode === ForwardMode.NewChat || this.session.inputAllowed) &&
          this.state.sdkReady).onClick(() => { this.submit() })
    }.width('100%').padding({ start: LengthMetrics.vp(this.selected.length > 0 ? 20 : 12),
      end: LengthMetrics.vp(this.selected.length > 0 ? 20 : 12), top: LengthMetrics.vp(0), bottom: LengthMetrics.vp(20) })
  }
  @Builder private selectedStrip() {
    if (this.selected.length > 0) {
      Row({ space: 12 }) {
        List({ space: 8 }) {
          ForEach(this.selected, (target: ForwardTarget) => {
            ListItem() {
              Button({ type: ButtonType.Circle }) {
                OsAvatar({ accountId: target.id, name: this.targetAvatarName(target.id, target.friend),
                  avatar: this.targetAvatar(target.id, target.friend), avatarSize: 40 })
              }.width(40).height(40).padding(0).backgroundColor(Color.Transparent).enabled(!this.submitting)
                .accessibilityText($r('app.string.os_remove')).onClick(() => this.toggleTarget(target.id, target.friend))
            }.transition(TransitionEffect.translate({ x: this.ui.direction === Direction.Rtl ? -12 : 12 }).combine(TransitionEffect.OPACITY))
          }, (target: ForwardTarget): string => target.key)
        }.listDirection(Axis.Horizontal).scrollBar(BarState.Off).height(40).layoutWeight(1)
        Button({ type: ButtonType.Circle }) {
          OsIcon({ source: $r('app.media.os_chevron_end'), iconSize: 20 })
        }.id('forward-selected-details').width(40).height(40).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.os_team_selected', this.selected.length.toString())).onClick(() => this.showSelected(true))
      }.direction(this.ui.direction).width('100%').height(52)
        .transition(TransitionEffect.translate({ x: this.ui.direction === Direction.Rtl ? -20 : 20 }).combine(TransitionEffect.OPACITY))
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
    }
  }
  @Builder private selectedList() {
    Column() {
      OsDestinationHeader({ title: $r('app.string.os_team_selected', this.selected.length.toString()), centered: true,
        actionText: $r('app.string.os_done'), glassAction: true, onBack: () => this.showSelected(false), onAction: () => this.showSelected(false) })
      List() {
        ForEach(this.selected, (target: ForwardTarget) => {
          ListItem() {
            Row({ space: 12 }) {
              OsAvatar({ accountId: target.id, name: this.targetAvatarName(target.id, target.friend), avatar: this.targetAvatar(target.id, target.friend), avatarSize: 40 })
              Text(this.targetSearch(target.id, target.friend).primaryText).fontSize(16).fontColor($r('app.color.os_text_primary'))
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1).textAlign(TextAlign.Start)
              Button({ type: ButtonType.Circle }) {
                OsIcon({ source: $r('app.media.os_close'), iconSize: 20, tint: $r('app.color.os_text_secondary') })
              }.width(40).height(40).backgroundColor(Color.Transparent).enabled(!this.submitting)
                .accessibilityText($r('app.string.os_remove')).onClick(() => this.toggleTarget(target.id, target.friend))
            }.direction(this.ui.direction).width('100%').height(64)
              .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
          }
        }, (target: ForwardTarget): string => target.key)
      }.width('100%').layoutWeight(1).padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) }).scrollBar(BarState.Off)
    }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
  }
  @Builder private pickerBody() {
    Column() {
      if (this.mode === ForwardMode.NewChat) {
        MessagePageHeader({ title: $r('app.string.os_new_chat'), onBack: () => this.dismiss() })
      }
      Row() {
        OsSearchField({ value: this.query, placeholder: $r('app.string.os_search'), placeholderTint: $r('app.color.os_text_tertiary'),
          onChange: (value: string) => { this.query = value } })
      }.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(22), bottom: LengthMetrics.vp(10) })
      this.selectedStrip()
      Tabs({ index: this.category }) {
        TabContent() { Column() { this.targets(0) }.width('100%').height('100%') }.tabBar(SubTabBarStyle.of($r('app.string.os_msg_recent_chats')).labelStyle({ font: { size: 14, weight: FontWeight.Normal }, selectedColor: $r('app.color.os_text_primary'), unselectedColor: $r('app.color.os_text_secondary') })
          .padding({ left: 0, right: 0, top: 10, bottom: 10 }).indicator({ color: $r('app.color.os_text_primary'), width: '100%', height: 1 }))
        TabContent() { Column() { this.targets(1) }.width('100%').height('100%') }.tabBar(SubTabBarStyle.of($r('app.string.os_forward_friends')).labelStyle({ font: { size: 14, weight: FontWeight.Normal }, selectedColor: $r('app.color.os_text_primary'), unselectedColor: $r('app.color.os_text_secondary') })
          .padding({ left: 0, right: 0, top: 10, bottom: 10 }).indicator({ color: $r('app.color.os_text_primary'), width: '100%', height: 1 }))
        TabContent() { Column() { this.targets(2) }.width('100%').height('100%') }.tabBar(SubTabBarStyle.of($r('app.string.os_groups')).labelStyle({ font: { size: 14, weight: FontWeight.Normal }, selectedColor: $r('app.color.os_text_primary'), unselectedColor: $r('app.color.os_text_secondary') })
          .padding({ left: 0, right: 0, top: 10, bottom: 10 }).indicator({ color: $r('app.color.os_text_primary'), width: '100%', height: 1 }))
      }.barHeight(44).barMode(BarMode.Fixed).animationDuration(180).layoutWeight(1).width('100%')
        .onChange((index: number) => this.category = index)
      this.footer()
    }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
  }
  @Builder private picker() {
    Tabs({ controller: this.selectionPages }) {
      TabContent() { this.pickerBody() }
      TabContent() { this.selectedList() }
    }.barHeight(0).barWidth(0).scrollable(false).animationDuration(240)
      .direction(this.ui.direction).width('100%').height('100%')
  }
  build() {
    NavDestination() {
      Stack() {
        if (this.ready && this.mode === ForwardMode.NewChat) { this.picker() }
      }.width('100%').height('100%')
        .bindSheet(this.sheetOpen, this.picker, { height: '90%', dragBar: false, showClose: false,
          preferType: SheetType.BOTTOM, backgroundColor: $r('app.color.os_background'), maskColor: $r('app.color.os_overlay'),
          keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
          onWillDismiss: (action: DismissSheetAction) => this.dismissSheet(action),
          onDisappear: () => this.dismiss() })
    }.hideTitleBar(true).mode(NavDestinationMode.DIALOG).backgroundColor(Color.Transparent)
      .onReady((context: NavDestinationContext) => {
        this.stack = context.pathStack
        const params = context.pathInfo.param as ForwardRouteParams
        this.mode = params?.mode ?? ForwardMode.NewChat
        this.session = this.state.session(params?.conversationId ?? '')
        const ids = params?.messageClientIds ?? []
        this.messages = ids.map((id: string): MessageModel | undefined => resolveSavedContent(this.session, this.state.saved, id))
          .filter((model: MessageModel | undefined): boolean => model !== undefined) as MessageModel[]
        this.state.loadForwardTargets()
        this.ready = true
      }).onShown(() => {
        this.active = true; this.closing = false; this.pageGeneration++; this.submitting = false
        this.sheetOpen = this.mode !== ForwardMode.NewChat
        this.loadGroups()
      }).onHidden(() => { this.active = false; this.closing = true; this.pageGeneration++; this.sheetOpen = false; this.attempts.clear() })
      .onDisAppear(() => { this.active = false; this.closing = true; this.pageGeneration++ })
      .onBackPressed(() => {
        if (this.selectedPage) { this.showSelected(false); return true }
        if (this.sheetOpen) { this.dismiss(); return true }
        return false
      })
  }
}
