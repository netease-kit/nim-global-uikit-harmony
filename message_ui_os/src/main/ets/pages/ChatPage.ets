import { OsActiveChat, OsWindowSurface, OsWindowSurfaceKind } from '@nimkit-overseas/chat_core_os'
import { LengthMetrics } from '@kit.ArkUI'
import { osMemberCount } from '@nimkit-overseas/chat_core_os'
import { V2NIMConversationType, V2NIMTeamType } from '@nimsdk/base'
import { pasteboard } from '@kit.BasicServicesKit'
import { AlertDialog as SystemAlertDialog } from '@ohos.arkui.advanced.Dialog'
import {
  OsAvatar, OsTeamAvatar, ChatCore, OsIcon, OsGlassButton, OsUiState, OsEmpty, OsCapabilities, RouteNames, ChatRouteParams
} from '@nimkit-overseas/chat_core_os'
import { MessageState } from '../state/MessageState'
import { GroupExitGuard } from '../state/GroupExitGuard'
import { MessagePins } from '../state/MessagePins'
import { ChatSession, ComposerPanel, ForwardMode, ForwardRouteParams } from '../state/ChatSession'
import { MessageModel } from '../model/MessageModel'
import { MessageContactParams } from '../model/MessageRouteParams'
import { MessageRow } from '../view/MessageRow'
import { MessageSelectionToolbar } from '../view/MessageSelectionToolbar'
import { MessageActions } from '../view/MessageActions'
import { TimelineRow } from '../view/TimelineRows'
import { TimelineDataSource } from '../view/TimelineDataSource'
import { MessageGeometry } from '../view/MessageGeometry'
import { ChatGlass } from '../view/ChatGlass'
import { ChatComposer } from '../view/ChatComposer'
import { ComposerEditorController } from '../view/ComposerEditorController'
import { TimelineLayout } from '../view/TimelineLayout'
import { animateComposerPanel, composerPanelExtent } from '../view/ComposerPanelLayout'
import { TimelinePosition } from '../logic/TimelinePosition'
import { showMessageTime } from '../logic/MessageBehavior'
import { MessageTimestamp } from '../view/MessageTimestamp'
import { canForward, canMergeForward, canSave } from '../logic/MessagePolicy'

@Builder
export function ChatPageBuilder() { ChatPage() }

@ComponentV2
export struct ChatPage {
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local session: ChatSession = new ChatSession('')
  @Local pins: MessagePins = new MessagePins()
  @Local groupExit: GroupExitGuard = new GroupExitGuard()
  private groupExitDialogVisible: boolean = false
  private groupExitDialog: CustomDialogController = new CustomDialogController({
    builder: SystemAlertDialog({ primaryTitle: $r('app.string.os_group_unavailable'),
      content: $r('app.string.os_group_exit_notice'),
      primaryButton: { value: $r('app.string.os_confirm'), action: () => { this.confirmGroupExit() } } }),
    autoCancel: true, cancel: () => { this.confirmGroupExit() } })
  @Local forwardChoice: boolean = false
  @Local highlightedId: string = ''
  @Local composerHeight: number = 58
  @Local timelineOffset: number = 0
  @Local composerOffset: number = 0
  private changingPanel: boolean = false
  @Local viewportHeight: number = 800
  @Local menuGeometry: MessageGeometry = new MessageGeometry()
  @Local viewportWidth: number = 402
  @Local editing: boolean = false
  @Local reactionOnly: boolean = false
  private contentTop: number = 0

  private timelineData: TimelineDataSource = new TimelineDataSource()
  private openMenu(model: MessageModel, geometry: MessageGeometry, expanded: boolean = false): void {
    this.reactionOnly = expanded
    this.menuGeometry = new MessageGeometry(geometry.x - this.contentLeft, geometry.y - this.contentTop,
      geometry.width, geometry.height, geometry.maxWidth)
    this.dismissInput()
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => this.session.openMenu(model, expanded))
  }
  private contentLeft: number = 0
  private stack: NavPathStack = new NavPathStack()
  private scroller: Scroller = new Scroller()
  private timeline: TimelinePosition = new TimelinePosition()
  private pageVisible: boolean = false
  private surfaceId: number = OsWindowSurface.allocate()
  @Monitor('session.selecting')
  private updateSelectionSurface(): void {
    if (!this.pageVisible) { return }
    OsWindowSurface.shared.show(this.surfaceId, OsWindowSurfaceKind.Plain, $r('app.color.os_background'), false, 0,
      this.session.selecting ? $r('app.color.os_surface') : $r('app.color.os_background'))
  }
  private pinFeedbackGeneration: number = 0
  private frameScheduled: boolean = false
  private userScrolling: boolean = false
  private inputController: ComposerEditorController = new ComposerEditorController()
  private avatarGeneration: number = 0

  @Monitor('groupExit.warning')
  private showGroupExitWarning(): void {
    if (!this.groupExit.warning) { this.groupExitDialogVisible = false; this.groupExitDialog.close(); return }
    if (!this.pageVisible || !this.groupExit.warning || this.groupExitDialogVisible) { return }
    this.groupExitDialogVisible = true
    this.groupExitDialog.open()
  }
  private async confirmGroupExit(): Promise<void> {
    if (!this.pageVisible || !this.groupExitDialogVisible || !this.groupExit.warning || this.groupExit.busy) { return }
    const session = this.session, account = ChatCore.sdk.loginService.getLoginUser()
    const removed = await this.groupExit.confirm()
    if (!this.pageVisible || !this.groupExit.warning || session !== this.session || account !== ChatCore.sdk.loginService.getLoginUser()) { return }
    this.groupExitDialogVisible = false
    this.groupExitDialog.close()
    if (!removed) { this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_action_failed') }) }
    // 沿旧群失效出口清空整个详情栈，避免退回名片/搜索后又进入已失效聊天。
    this.stack.clear(false)
  }
  private async refreshTeamAvatar(): Promise<void> {
    const session = this.session
    if (!this.pageVisible || !session.isGroup) { return }
    const sdk = ChatCore.sdk
    const account = sdk.loginService.getLoginUser()
    if (!account) { return }
    const generation = ++this.avatarGeneration
    const previous = session.team
    try {
      const type = sdk.conversationIdUtil.parseConversationType(session.conversationId) === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM ?
        V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER : V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL
      const team = await sdk.teamService!.getTeamInfo(sdk.conversationIdUtil.parseConversationTargetId(session.conversationId), type)
      if (this.pageVisible && generation === this.avatarGeneration && session === this.session && session.team === previous &&
        ChatCore.sdk === sdk && account === sdk.loginService.getLoginUser()) { session.team = team }
    } catch (_) {} // 查询失败保留已有头像，下次返回时重读。
  }
  private inputId(): string { return `novachat-composer-${this.session.conversationId}` }
  private changePanel(panel: ComposerPanel): void {
    if (this.session.panel === panel) { return }
    if (!this.pageVisible || !this.session.inputAllowed || this.session.selecting) {
      this.session.panel = panel
      this.composerOffset = 0; this.timelineOffset = 0
      return
    }
    const delta = composerPanelExtent(panel, this.editing) - composerPanelExtent(this.session.panel, this.editing)
    const follow = this.pageVisible && this.timeline.followingLatest && !this.timeline.anchorId
    this.changingPanel = true
    animateComposerPanel(this.getUIContext(), delta, () => {
      this.session.panel = panel
      this.composerHeight = Math.max(0, this.composerHeight + delta)
    }, () => { if (follow) { this.followTimelineViewport() } }, (offset: number) => {
      this.composerOffset = offset
      this.timelineOffset = follow ? offset : 0
    })
    this.changingPanel = false
  }
  private dismissInput(): void {
    this.inputController.stopEditing()
    this.changePanel(ComposerPanel.None)
    if (this.session.recordingHeld) { this.state.finishRecording(this.session, true) }
  }
  private focusInput(): void {
    if (!this.session.inputAllowed) { return }
    this.changePanel(ComposerPanel.None)
    this.getUIContext().getFocusController().requestFocus(this.inputId())
    this.inputController.caretPosition(this.session.cursorPosition)
  }
  private highlightTimer: number = -1

  @Monitor('session.anchorRevision')
  private scrollToAnchor(): void {
    if (!this.session.anchorId) { return }
    this.timeline.requestAnchor(this.session.anchorId)
    this.queueTimelineLayout()
  }
  @Monitor('session.messages')
  private onMessagesChanged(): void {
    this.timelineData.update(this.session.messages)
    const last = this.session.messages[this.session.messages.length - 1]
    if (last) { this.timeline.messagesChanged(last.message.messageClientId, last.message.isSelf, this.session.messages.length) }
    this.queueTimelineLayout()
  }
  private showLatest(): void { this.timeline.requestLatest(); this.queueTimelineLayout() }
  private navigationHeight(): number { return 60 }
  private viewportChanged(): void { this.timeline.viewportChanged(); this.queueTimelineLayout() }
  /** API12同步尺寸回调内跟随，使列表滚动参与当前原生键盘/布局动画，不再下一帧补跳。 */
  private followTimelineViewport(): void {
    this.timeline.viewportChanged()
    if (!this.pageVisible || !this.timeline.followingLatest || this.timeline.anchorId || this.session.messages.length === 0) { return }
    const index = this.timelineData.totalCount() - 1
    if (index < 0) { return }
    this.timeline.complete()
    this.scroller.scrollToIndex(index, false, ScrollAlign.END)
  }
  private onTimelineSizeChanged(oldSize: SizeOptions, size: SizeOptions): void {
    if (Number(size.width) <= 0 || Number(size.height) <= 0 ||
      (oldSize.height === size.height && oldSize.width === size.width)) { return }
    this.followTimelineViewport()
  }
  private onComposerSizeChanged(_oldSize: SizeOptions, size: SizeOptions): void {
    const height = Number(size.height)
    if (height > 0 && height !== this.composerHeight) {
      this.composerHeight = height
      if (!this.changingPanel) { this.followTimelineViewport() }
    }
  }
  private onTimelineRowAreaChanged(oldArea: Area, area: Area): void {
    if (oldArea.height !== area.height || oldArea.width !== area.width) { this.viewportChanged() }
  }
  private queueTimelineLayout(): void {
    if (!this.pageVisible || this.frameScheduled || !this.timeline.hasPending || this.session.messages.length === 0) { return }
    this.frameScheduled = true
    this.getUIContext().postFrameCallback(new TimelineLayout(() => {
      this.frameScheduled = false
      if (!this.pageVisible || !this.timeline.hasPending || this.session.messages.length === 0) { return }
      const anchorId = this.timeline.anchorId
      const index = anchorId ? this.timelineData.indexOf(anchorId) : this.timelineData.totalCount() - 1
      if (index < 0) { return }
      this.timeline.complete()
      this.scroller.scrollToIndex(index, false, anchorId ? ScrollAlign.CENTER : ScrollAlign.END)
      if (anchorId) {
        this.highlightedId = anchorId
        if (this.highlightTimer >= 0) { clearTimeout(this.highlightTimer) }
        this.highlightTimer = setTimeout(() => { this.highlightedId = '' }, 650)
      }
    }))
  }

  private navigate(name: string, messageClientId: string = ''): void {
    this.dismissInput()
    this.stack.pushPathByName(name, new ChatRouteParams(this.session.conversationId, messageClientId))
  }
  private openInfo(): void {
    if (this.session.isGroup) { this.openGroupSettings(); return }
    this.dismissInput()
    const params = new MessageContactParams()
    params.conversationId = this.session.conversationId
    params.accountId = this.session.peer?.accountId ||
      ChatCore.sdk.conversationIdUtil.parseConversationTargetId(this.session.conversationId)
    this.openContactProfile(params)
  }
  private openSenderProfile(model: MessageModel): void {
    if (!this.session.isGroup || !model.message.senderId || model.message.senderId === this.state.accountId) { return }
    this.dismissInput()
    const params = new MessageContactParams()
    params.conversationId = this.session.conversationId
    params.accountId = model.message.senderId
    this.openContactProfile(params)
  }
  private openContactProfile(params: MessageContactParams): void {
    const route = RouteNames.CONTACT_INFO
    const names = this.stack.getAllPathName()
    const matching: number[] = []
    const remove: number[] = []
    names.forEach((name: string, index: number): void => {
      if (name !== RouteNames.CONTACT_INFO && name !== RouteNames.GROUP_PROFILE) { return }
      const previous = this.stack.getParamByIndex(index) as MessageContactParams | undefined
      const same = name === route && previous?.accountId === params.accountId
      if (same) { matching.push(index) } else { remove.push(index) }
    })
    const keep = matching.length > 0 ? matching[matching.length - 1] : -1
    matching.slice(0, -1).forEach((index: number): void => { remove.push(index) })
    if (remove.length > 0) { this.stack.removeByIndexes(remove) }
    if (keep >= 0) {
      this.stack.moveIndexToTop(keep - remove.filter((index: number): boolean => index < keep).length)
    } else { this.stack.pushPathByName(route, params) }
  }

  private openGroupSettings(): void {
    if (!this.session.isGroup) { return }
    this.dismissInput()
    const params = new MessageContactParams()
    params.conversationId = this.session.conversationId
    params.teamId = ChatCore.sdk.conversationIdUtil.parseConversationTargetId(this.session.conversationId)
    this.stack.pushPathByName(RouteNames.GROUP_INFO, params)
  }
  private callAllowed(): boolean {
    return !this.session.isGroup && this.session.isFriend && this.session.inputAllowed &&
      OsCapabilities.callsEnabled && OsCapabilities.onCall !== undefined && !!this.session.peer?.accountId
  }
  private startCall(video: boolean): void {
    if (!this.callAllowed()) { return }
    this.dismissInput()
    OsCapabilities.onCall?.(this.session.peer?.accountId ?? '', video)
  }
  private openMessage(model: MessageModel): void {
    if (this.session.selecting) { this.session.toggleSelected(model); return }
    if (model.recalled) { return }
    if (model.message.messageType === 0 || model.multiLine) {
      this.navigate(RouteNames.MESSAGE_TEXT, model.message.messageClientId)
    } else if (model.message.messageType === 1 || model.message.messageType === 3) {
      this.navigate(RouteNames.MEDIA_PREVIEW, model.message.messageClientId)
    } else if (model.message.messageType === 2) { this.state.playAudio(model).catch(() => { this.session.actionFailed = true }) }
    else if (model.message.messageType === 6) { this.state.openFile(model).catch(() => { this.session.actionFailed = true }) }
    else if (model.message.messageType === 4) { this.state.openLocation(model).catch(() => { this.session.actionFailed = true }) }
    else if (model.merge) { this.navigate(RouteNames.MERGE_DETAIL, model.message.messageClientId) }
    else if (model.message.messageType === 12 && !this.session.isGroup && this.session.isFriend && this.session.inputAllowed && OsCapabilities.callsEnabled) {
      OsCapabilities.onCall?.(this.session.peer?.accountId ?? '', model.call?.type === 2)
    }
  }
  private copyMessage(model: MessageModel): void {
    if ((model.message.messageType !== 0 && !model.multiLine) || model.recalled) { return }
    pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN,
      model.copyText)).then(() => {
        this.session.closeMenu()
        this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_copied') })
      }).catch(() => { this.session.actionFailed = true })
  }
  private async togglePin(model: MessageModel): Promise<void> {
    if (!this.pageVisible || !this.pins.canToggle(model)) { return }
    const session = this.session, generation = this.pinFeedbackGeneration
    session.closeMenu()
    const success = await this.pins.toggle(model)
    if (this.pageVisible && generation === this.pinFeedbackGeneration && session === this.session && !success) { session.actionFailed = true }
  }
  private deleteMessages(models: MessageModel[]): void {
    AlertDialog.show({
      title: $r('app.string.os_msg_delete_title'), message: $r('app.string.os_msg_delete_body'),
      primaryButton: { value: $r('app.string.os_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.os_delete'), fontColor: $r('app.color.os_danger'),
        action: () => { this.state.deleteMessages(this.session, models) } }
    })
  }
  private forward(models: MessageModel[], mode: ForwardMode): void {
    this.forwardChoice = false; this.session.closeMenu()
    this.stack.pushPathByName(RouteNames.FORWARD_SELECT,
      new ForwardRouteParams(this.session.conversationId,
        models.map((model: MessageModel): string => model.message.messageClientId), mode))
  }
  private previousMessage(model: MessageModel): MessageModel | undefined {
    return this.timelineData.previous(model)
  }
  private showAvatar(model: MessageModel): boolean {
    const previous = this.previousMessage(model)
    if (!previous) { return true }
    return previous.message.senderId !== model.message.senderId ||
      model.message.createTime - previous.message.createTime > 180000 || previous.recalled
  }
  private showDate(model: MessageModel): boolean {
    return showMessageTime(model.message.createTime, this.previousMessage(model)?.message.createTime)
  }
  private canForwardSelection(): boolean {
    return this.session.selected.length > 0 && this.session.selected.length <= 10 && this.session.selected.every((model: MessageModel): boolean =>
      canForward(model.message.messageType, model.recalled, model.forwardBlocked, model.customType))
  }

  private canMergeSelection(): boolean {
    return this.session.selected.length > 0 && this.session.selected.length <= 100 && this.session.selected.every((model: MessageModel): boolean =>
      canMergeForward(model.message.messageType, model.recalled, model.forwardBlocked, model.merge?.depth ?? 0))
  }

  @Builder
  private iconButton(icon: Resource, label: Resource, onPress: () => void) {
    Button({ type: ButtonType.Circle }) {
      OsIcon({ source: icon, iconSize: 21, tint: $r('app.color.os_link') })
    }.width(38).height(38).backgroundColor($r('app.color.os_background'))
      .accessibilityText(label).onClick(onPress)
  }
  @Builder
  private moreItem(label: Resource, onPress: () => void, actionEnabled: boolean = true) {
    Button() {
      Text(label).fontSize(15).fontColor($r('app.color.os_text_primary')).width('100%').textAlign(TextAlign.Start)
    }.width(220).height(44).backgroundColor($r('app.color.os_surface')).enabled(actionEnabled).onClick(onPress)
  }
  @Builder
  private header() {
    Row({ space: 0 }) {
      OsGlassButton({ source: $r('app.media.os_chat_back'), label: $r('app.string.os_back'), iconSize: 24, onPress: () => this.stack.pop() })
        .margin({ end: LengthMetrics.vp(12) })
      if (this.session.isGroup) {
        OsTeamAvatar({ teamId: this.session.team?.teamId ?? this.session.conversationId,
          name: this.session.avatarName, avatar: this.session.avatar, avatarSize: 40 }).margin({ end: LengthMetrics.vp(8) }).onClick(() => this.openInfo())
      } else {
        OsAvatar({ accountId: this.session.peer?.accountId || this.session.conversationId,
          name: this.session.avatarName, avatar: this.session.avatar, avatarSize: 40,
          online: this.session.online || this.session.typing,
          onlineColor: this.session.typing ? $r('app.color.os_link') : $r('app.color.os_online'),
          onlineBorderColor: $r('app.color.os_background') }).margin({ end: LengthMetrics.vp(8) }).onClick(() => this.openInfo())
      }
      Column({ space: 2 }) {
        Text(this.session.title).fontSize(14).lineHeight(18).fontColor($r('app.color.os_text_primary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.session.isGroup && this.session.memberCount > 0) {
          Text(osMemberCount(getContext(this).resourceManager, this.session.memberCount, this.ui.language)).fontSize(12).lineHeight(16)
            .fontColor($r('app.color.os_text_secondary'))
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1).onClick(() => this.openInfo())
      if (this.session.isGroup) {
        OsGlassButton({ source: $r('app.media.os_chat_more'), label: $r('app.string.os_more'),
          iconSize: 24, onPress: () => this.openGroupSettings() })
      } else if (OsCapabilities.callsEnabled) {
        Row({ space: 8 }) {
          OsGlassButton({ source: $r('app.media.os_audio'), label: $r('app.string.os_audio'),
            buttonEnabled: this.callAllowed(), iconSize: 24, onPress: () => this.startCall(false) })
          OsGlassButton({ source: $r('app.media.os_video'), label: $r('app.string.os_video'),
            buttonEnabled: this.callAllowed(), iconSize: 24, onPress: () => this.startCall(true) })
        }.direction(this.ui.direction)
      }
    }.direction(this.ui.direction).width('100%').height(60)
      .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
  }
  @Builder
  private selectionHeader() {
    Stack() {
      Text($r('app.string.os_team_selected', this.session.selectedIds.length.toString()))
        .fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').textAlign(TextAlign.Center)
        .padding({ left: 68, right: 68 }).hitTestBehavior(HitTestMode.None)
      Row() {
        OsGlassButton({ source: $r('app.media.os_chat_back'),
          label: $r('app.string.os_back'), onPress: () => this.session.endSelection() })
        Blank().layoutWeight(1)
      }.direction(this.ui.direction).width('100%').padding({ left: 16, right: 16 })
    }.width('100%').height(60)
  }
  @Builder private selectionFooter() {
    MessageSelectionToolbar({ session: this.session, sdkReady: this.state.sdkReady,
      onForward: (models: MessageModel[], mode: ForwardMode) => this.forward(models, mode),
      onDelete: (models: MessageModel[]) => this.deleteMessages(models) })
  }
  @Builder
  private forwardPicker() {
    Stack() {
      Row() {}.width('100%').height('100%').backgroundColor($r('app.color.os_shadow'))
        .onClick(() => { this.forwardChoice = false })
      Column({ space: 4 }) {
        Text($r('app.string.os_msg_forward')).fontSize(16).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.os_text_primary')).padding(14)
        this.moreItem($r('app.string.os_msg_forward_separately'), () => this.forward(this.session.selected, ForwardMode.Normal), this.canForwardSelection())
        this.moreItem($r('app.string.os_msg_forward_merged'), () => this.forward(this.session.selected, ForwardMode.Merge), this.canMergeSelection())
        this.moreItem($r('app.string.os_cancel'), () => { this.forwardChoice = false })
      }.padding(8).borderRadius(18).backgroundColor($r('app.color.os_surface'))
    }.width('100%').height('100%')
  }

  @Builder
  private messageItem(model: MessageModel) {
    MessageRow({ model: model, accountId: this.state.accountId, group: this.session.isGroup,
                      showAvatar: this.showAvatar(model), startsAfterTime: this.showDate(model), selecting: this.session.selecting,
                      selected: this.session.selectedIds.includes(model.message.messageClientId),
                      highlighted: this.highlightedId === model.message.messageClientId,
                      pinOperator: this.pins.isPinned(model) ? this.pins.operatorName(model) : '',
                      focusHidden: this.session.activeMessage?.message.messageClientId === model.message.messageClientId,
                      onOpen: (item: MessageModel) => this.openMessage(item),
                      onAvatar: (item: MessageModel) => this.openSenderProfile(item),
                      onLongPress: (item: MessageModel, geometry: MessageGeometry) => this.openMenu(item, geometry),
                      onSelect: (item: MessageModel) => this.session.toggleSelected(item),
                      onReply: (item: MessageModel) => { this.state.locateMessage(this.session, item.message.messageClientId) },
                      onReaction: (item: MessageModel, index: number) => { this.state.toggleReaction(this.session, item, index) },
                      onAddReaction: (item: MessageModel, geometry: MessageGeometry) => this.openMenu(item, geometry, true),
                      onReceipt: (item: MessageModel) => this.navigate(RouteNames.READ_RECEIPTS, item.message.messageClientId),
                      onRetry: (item: MessageModel) => { this.state.retryMessage(this.session, item) },
                      onReedit: (item: MessageModel) => {
                        this.session.updateDraft(item.originalText); this.session.cursorPosition = this.session.draft.length
                        this.focusInput()
                      },
                      onLink: (url: string) => { this.state.openLink(url) } })
  }

  build() {
    NavDestination() {
      Stack() {
        RelativeContainer() {
        Column() {
          if (this.session.messages.length === 0) {
            OsEmpty({ title: this.session.failed ? $r('app.string.os_load_failed') : $r('app.string.os_msg_empty_chat'),
              loading: this.session.loading, retry: this.session.failed,
              onRetry: () => { this.state.openChat(this.session) } }).layoutWeight(1)
                .parallelGesture(TapGesture({ distanceThreshold: 8 }).onAction(() => this.dismissInput()))
          } else {
            List({ scroller: this.scroller }) {
              LazyForEach(this.timelineData, (row: TimelineRow) => {
                ListItem() {
                  Column() {
                    if (this.showDate(row.models[0])) {
                      MessageTimestamp({ timestamp: row.models[0].message.createTime })
                    }
                    this.messageItem(row.models[0])
                  }.width('100%').onAreaChange((oldArea: Area, area: Area) => this.onTimelineRowAreaChanged(oldArea, area))
                }
              }, (row: TimelineRow): string => row.key)
            }.layoutWeight(1).width('100%').scrollBar(BarState.Off).cachedCount(8, true).clip(false).contentStartOffset(this.navigationHeight())
              .contentEndOffset(this.session.selecting ? 84 : this.composerHeight + 12)
              .onReachStart(() => { this.state.loadEarlier(this.session) })
              .maintainVisibleContentPosition(true)
              .onAppear(() => this.queueTimelineLayout())
              .onSizeChange((oldSize: SizeOptions, size: SizeOptions) => this.onTimelineSizeChanged(oldSize, size))
              .onWillScroll((_offset: number, _state: ScrollState, source: ScrollSource) => {
                this.userScrolling = source === ScrollSource.DRAG || source === ScrollSource.FLING ||
                  source === ScrollSource.OTHER_USER_INPUT || source === ScrollSource.SCROLL_BAR ||
                  source === ScrollSource.SCROLL_BAR_FLING
                if (this.userScrolling) { this.timeline.observeUserPosition(false) }
              })
              .onDidScroll(() => {
                if (this.userScrolling) { this.timeline.observeUserPosition(this.scroller.isAtEnd()) }
              })
              .onScrollStop(() => {
                if (this.userScrolling) { this.timeline.observeUserPosition(this.scroller.isAtEnd()) }
                this.userScrolling = false
              })
              .parallelGesture(TapGesture({ distanceThreshold: 8 }).onAction(() => this.dismissInput()))
          }
        }.id('chat-timeline').width('100%').height('100%').translate({ y: this.timelineOffset })
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        ChatGlass().id('chat-navigation-material').width('100%').height(60)
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        if (!this.session.selecting) {
          ChatGlass({ bottom: true }).id('chat-composer-material').width('100%').height(this.composerHeight).translate({ y: this.composerOffset })
            .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
        }
        Column() {
          if (this.session.selecting) { this.selectionHeader() } else { this.header() }
        }.id('chat-navigation').width('100%')
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        if (this.session.selecting) {
          Column() { this.selectionFooter() }.id('chat-selection-toolbar').width('100%')
            .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
        }
        if (!this.session.selecting) {
          Column() {
            ChatComposer({ session: this.session, controller: this.inputController, inputId: this.inputId(), keyboardVisible: this.editing,
              onEditing: (editing: boolean) => { this.editing = editing },
              onPanelChange: (panel: ComposerPanel) => this.changePanel(panel),
              onSubmitted: () => this.showLatest(), onReapply: () => {
                if (this.state.sdkReady) { this.state.requestFriend(this.session) } else { this.openInfo() }
              } })
          }.id('chat-composer').width('100%').translate({ y: this.composerOffset })
            .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
            .onSizeChange((oldSize: SizeOptions, size: SizeOptions) => this.onComposerSizeChanged(oldSize, size))
        }

        }.width('100%').height('100%').clip(true).blur(this.session.activeMessage ? 20 : 0)
          .accessibilityLevel(this.session.activeMessage ? 'no-hide-descendants' : 'auto')

        if (this.session.activeMessage) {
          MessageActions({ session: this.session, model: this.session.activeMessage, geometry: this.menuGeometry, reactionOnly: this.reactionOnly, viewportWidth: this.viewportWidth, viewportHeight: this.viewportHeight,
            pinned: this.pins.isPinned(this.session.activeMessage), pinEnabled: this.pins.canToggle(this.session.activeMessage),
            onPin: (model: MessageModel) => { this.togglePin(model) },
            onReply: (model: MessageModel) => { this.session.quote(model); this.focusInput() },
            onForward: (model: MessageModel) => this.forward([model], ForwardMode.Normal),
            onDelete: (model: MessageModel) => this.deleteMessages([model]),
            onCopy: (model: MessageModel) => this.copyMessage(model) })
        }
        if (this.forwardChoice) { this.forwardPicker() }
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
        .onAreaChange((_old: Area, area: Area) => {
          if (this.viewportWidth !== Number(area.width) && this.session.activeMessage) { this.session.closeMenu() }
          this.viewportWidth = Number(area.width); this.viewportHeight = Number(area.height)
          this.contentTop = Number(area.globalPosition.y); this.contentLeft = Number(area.globalPosition.x)
        })
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      MessageState.attach(this.getUIContext().getHostContext())
      const params = context.pathInfo.param as ChatRouteParams
      this.timeline.reset(params?.messageClientId ?? '')
      this.session = this.state.session(params?.conversationId ?? '')
      this.timelineData.update(this.session.messages)
      this.session.anchorId = ''
      this.state.enterChat(this.session).then(() => {
        if (params?.messageClientId) { this.state.locateMessage(this.session, params.messageClientId) }
        else { this.queueTimelineLayout() }
      })
    }).onShown(() => {
      this.pinFeedbackGeneration++
      this.pins.show(this.session).catch(() => {})
      OsActiveChat.shared.show(this.session.conversationId)
      this.pageVisible = true; this.updateSelectionSurface(); this.state.setVisible(this.session, true); this.queueTimelineLayout(); this.refreshTeamAvatar()
      this.groupExit.show(this.session.conversationId)
    })
      .onHidden(() => { OsWindowSurface.shared.hide(this.surfaceId); OsActiveChat.shared.hide(this.session.conversationId); this.pageVisible = false; this.groupExit.hide(); this.groupExitDialogVisible = false; this.groupExitDialog.close(); this.pinFeedbackGeneration++; this.pins.hide(); this.avatarGeneration++; this.dismissInput(); this.state.setVisible(this.session, false) }).onBackPressed(() => {
      if (this.session.activeMessage) { this.session.closeMenu(); return true }
      if (this.session.recordingHeld || this.session.recording) { this.state.finishRecording(this.session, true); return true }
      if (this.session.selecting) { this.session.endSelection(); return true }
      if (this.forwardChoice) { this.forwardChoice = false; return true }
      if (this.session.panel !== ComposerPanel.None) { this.dismissInput(); return true }
      return false
    }).onDisAppear(() => {
      OsWindowSurface.shared.hide(this.surfaceId)
      this.pageVisible = false
      this.groupExit.hide(); this.groupExitDialogVisible = false
      this.groupExitDialog.close()
      this.pinFeedbackGeneration++; this.pins.hide()
      this.dismissInput()
      this.state.closeChat(this.session)
      if (this.highlightTimer >= 0) { clearTimeout(this.highlightTimer) }
    })
  }
}
