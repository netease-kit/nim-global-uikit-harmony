import { LengthMetrics, promptAction } from '@kit.ArkUI'
import { V2NIMFriend } from '@nimsdk/base'
import { ChatCore, ChatRouteParams, RouteNames, OsUiState, OsAvatar, OsTeamAvatar, OsIcon, OsInputClearButton, OsGlassButton,
  OsSearchField, OsWindowSurface, OsWindowSurfaceKind, osPersonSearch, randomTeamAvatar } from '@nimkit-overseas/chat_core_os'
import { ContactState } from '../state/ContactState'
import { ContactDataSource } from '../state/ContactDataSource'
import { ContactSectionRow } from '../view/ContactSectionRows'
import { ContactIndexStrategy } from '../view/ContactIndex'
import { createContactIndexStrategy } from '../view/ContactIndexNative'
import { TeamChoiceRow } from '../view/TeamWidgets'
import { ContactListEmpty } from '../view/ContactWidgets'
import { pickTeamAvatarPhoto, uploadTeamAvatarUri } from '../view/TeamAvatarUpload'
import { teamCreationParams } from '../view/TeamCreation'
import { teamConversationId } from '../view/TeamConversationId'
import { openProfileChat } from '../view/ProfileNavigation'

/** 创建页只管理选人与可选资料；SDK提交和两类群权限仍由ContactState负责。 */
@ComponentV2
export struct CreateTeamPage {
  @Param discussion: boolean = false
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local selected: string[] = []
  @Local step: string = 'members'
  @Local selectedMode: boolean = false
  @Local query: string = ''
  @Local groupName: string = ''
  @Local groupAvatar: string = ''
  @Local submitting: boolean = false
  @Local groupAvatarPreview: string = ''
  @Local avatarBusy: boolean = false
  private avatarGeneration: number = 0
  @Local friendCount: number = 0
  private defaultAvatar: string = ''
  private activePage: boolean = false
  private avatarPickerOpen: boolean = false
  private surfaceId: number = OsWindowSurface.allocate()
  private friends: ContactDataSource<ContactSectionRow<V2NIMFriend>> = new ContactDataSource<ContactSectionRow<V2NIMFriend>>()
  private indexStrategy?: ContactIndexStrategy
  private indexLanguage: string = ''
  private friendRowKey(row: ContactSectionRow<V2NIMFriend>): string {
    return `${row.item.accountId}:${row.section}:${row.startsSection}:` +
      `${this.state.name(row.item.accountId)}:${this.state.avatar(row.item.accountId)}`
  }

  @Monitor('state.friends', 'state.users', 'query', 'ui.language', 'state.currentAccountId')
  refreshFriends(): void {
    if (!this.indexStrategy || this.indexLanguage !== this.ui.language) {
      this.indexLanguage = this.ui.language
      this.indexStrategy = createContactIndexStrategy(this.ui.language)
    }
    const friends = this.state.sortedFriends('').filter(friend => friend.accountId !== this.state.currentAccountId &&
      osPersonSearch(friend.accountId, this.query, this.state.user(friend.accountId), this.state.friend(friend.accountId)).matches)
    this.friends.replace(
      this.indexStrategy.project(friends, friend => this.state.name(friend.accountId), friend => friend.accountId).rows,
      row => this.friendRowKey(row))
    this.friendCount = friends.length
  }
  private toggle(id: string): void {
    if (this.submitting || !id || id === this.state.currentAccountId) { return }
    this.selected = this.selected.includes(id) ? this.selected.filter(value => value !== id) : this.selected.concat([id])
  }
  private continueCreation(): void {
    if (this.selected.length === 0 || this.submitting || this.state.busy) { return }
    this.getUIContext().getFocusController().clearFocus()
    this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, () => {
      this.selectedMode = false
      this.step = 'details'
    })
  }
  private back(): void {
    if (this.submitting) { return }
    this.getUIContext().getFocusController().clearFocus()
    if (this.selectedMode || this.step === 'details') {
      this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, () => {
        if (this.selectedMode) { this.selectedMode = false }
        else { this.step = 'members' }
      })
    } else { this.pathStack.pop() }
  }
  private async save(): Promise<void> {
    if (!this.activePage || this.step !== 'details' || this.submitting || this.avatarBusy || this.state.busy || this.selected.length === 0) { return }
    const account = this.state.currentAccountId
    if (!account || ChatCore.sdk.loginService.getLoginUser() !== account) { return }
    const members = this.selected.slice()
    const names = [this.state.user(account)?.name || account].concat(members.map(id => this.state.user(id)?.name || id))
    const params = teamCreationParams(this.groupName, '', this.groupAvatar || this.defaultAvatar, this.discussion, names)
    this.getUIContext().getFocusController().clearFocus()
    this.submitting = true
    try {
      const team = await this.state.onCreateTeam(params, members)
      if (!team || !this.activePage || account !== this.state.currentAccountId || ChatCore.sdk.loginService.getLoginUser() !== account) { return }
      const conversationId = teamConversationId(team.teamId, team.teamType)
      if (this.pathStack.getAllPathName().includes(RouteNames.CHAT)) {
        this.pathStack.pop(undefined, false)
        openProfileChat(this.pathStack, conversationId)
      } else { this.pathStack.replacePathByName(RouteNames.CHAT, new ChatRouteParams(conversationId)) }
    } finally { this.submitting = false }
  }
  private async pickAvatar(): Promise<void> {
    if (!this.activePage || this.submitting || this.avatarBusy) { return }
    const context = this.getUIContext().getHostContext()
    const account = this.state.currentAccountId
    const identity = ChatCore.sdk
    const generation = ++this.avatarGeneration
    const current = (): boolean => this.activePage && generation === this.avatarGeneration &&
      account === this.state.currentAccountId && ChatCore.sdk === identity && identity.loginService.getLoginUser() === account
    if (!context || !account || !current()) { return }
    const previousPreview = this.groupAvatarPreview
    this.avatarBusy = true
    this.avatarPickerOpen = true
    try {
      let uri = ''
      try { uri = await pickTeamAvatarPhoto() } finally { this.avatarPickerOpen = false }
      if (!current() || !uri) { return }
      this.groupAvatarPreview = uri
      const url = await uploadTeamAvatarUri(uri, context.cacheDir, account, current)
      if (current()) { this.groupAvatar = url }
    } catch (_) {
      if (current()) {
        this.groupAvatarPreview = previousPreview
        promptAction.showToast({ message: $r('app.string.os_load_failed') })
      }
    } finally { if (generation === this.avatarGeneration) { this.avatarBusy = false } }
  }
  @Builder private header() {
    Stack() {
      Text(this.step === 'details' ? $r('app.string.os_create_group_chat') :
        $r('app.string.os_create_selected_members', this.selected.length.toString()))
        .fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
        .direction(this.ui.direction).textAlign(TextAlign.Center).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%').padding({ start: LengthMetrics.vp(76), end: LengthMetrics.vp(76) }).hitTestBehavior(HitTestMode.None)
      Row() {
        OsGlassButton({ source: $r('app.media.os_chat_back'),
          label: $r('app.string.os_back'), buttonEnabled: !this.submitting, onPress: () => this.back() })
        Blank().layoutWeight(1)
        if (this.step === 'details' || this.selectedMode) {
          Button($r('app.string.os_done')).id('create-team-done').fontSize(17).fontColor($r('app.color.os_link'))
            .width(72).height(44).padding(0).borderRadius(22).backgroundColor(Color.Transparent).backgroundBlurStyle(BlurStyle.Thin)
            .linearGradient({ angle: 180, colors: [[$r('app.color.os_chat_nav_top'), 0], [$r('app.color.os_chat_nav_bottom'), 1]] })
            .border({ width: 1, color: $r('app.color.os_chat_nav_border'), radius: 22 })
            .enabled(!this.submitting && (this.selectedMode || (!this.state.busy && !this.avatarBusy && this.selected.length > 0)))
            .onClick(() => { if (this.selectedMode) { this.selectedMode = false } else { this.save() } })
        }
      }.direction(this.ui.direction).width('100%').height(60)
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
    }.width('100%').height(60)
  }
  @Builder private selectedStrip() {
    if (this.selected.length > 0) {
      Row({ space: 12 }) {
        Scroll() {
          Row({ space: 12 }) {
            ForEach(this.selected, (id: string) => {
              Button({ type: ButtonType.Circle }) {
                OsAvatar({ accountId: id, name: this.state.avatarName(id), avatar: this.state.avatar(id), avatarSize: 44 })
              }.width(44).height(44).padding(0).backgroundColor(Color.Transparent)
                .accessibilityText(this.state.name(id)).onClick(() => this.toggle(id))
            }, (id: string) => id)
          }.direction(this.ui.direction)
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
          .align(this.ui.direction === Direction.Rtl ? Alignment.End : Alignment.Start)
        Button({ type: ButtonType.Circle }) {
          OsIcon({ source: $r('app.media.os_chevron_end'),
            iconSize: 16, tint: $r('app.color.os_text_tertiary') })
        }.id('create-team-selected-list').width(24).height(44).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.os_team_selected', this.selected.length.toString()))
          .onClick(() => {
            this.getUIContext().getFocusController().clearFocus()
            this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => this.selectedMode = true)
          })
      }.direction(this.ui.direction).width('100%').padding({ top: LengthMetrics.vp(24), bottom: LengthMetrics.vp(18), start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
    }
  }
  @Builder private memberPicker() {
    Column() {
      if (this.selectedMode) {
        List() {
          ForEach(this.selected, (id: string) => {
            ListItem() { TeamChoiceRow({ accountId: id, remove: true, onPress: () => this.toggle(id) }) }
          }, (id: string) => id)
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      } else {
        OsSearchField({ value: this.query, placeholder: $r('app.string.os_search'),
          placeholderTint: $r('app.color.os_text_tertiary'), onChange: value => this.query = value })
          .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(10), bottom: LengthMetrics.vp(6) })
        this.selectedStrip()
        List() {
          LazyForEach(this.friends, (row: ContactSectionRow<V2NIMFriend>) => {
            ListItem() {
              Column() {
                if (row.startsSection) {
                  Text(row.section).fontSize(12).fontColor($r('app.color.os_text_tertiary')).width('100%')
                    .direction(this.ui.direction).textAlign(TextAlign.Start).height(30)
                    .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
                    .margin({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) }).width('calc(100% - 40vp)')
                }
                TeamChoiceRow({ accountId: row.item.accountId, query: this.query, selected: this.selected.includes(row.item.accountId),
                  onPress: () => this.toggle(row.item.accountId) })
              }.width('100%')
            }
          }, (row: ContactSectionRow<V2NIMFriend>) => this.friendRowKey(row))
          if (this.friendCount === 0 || this.state.failed) {
            ListItem() { ContactListEmpty({ title: $r('app.string.os_empty_contacts'), loading: this.state.loading,
              failed: this.state.failed, onRetry: () => this.state.onLoadContacts() }) }.height(180)
          }
        }.width('100%').layoutWeight(1).cachedCount(5).scrollBar(BarState.Off).padding({ bottom: 12 })
      }
      Button($r('app.string.os_create_group_chat')).id('create-team-continue').fontSize(17).fontColor(Color.White)
        .height(40).width('calc(100% - 40vp)').borderRadius(20).backgroundColor($r('app.color.os_link'))
        .enabled(this.selected.length > 0 && !this.state.busy).onClick(() => this.continueCreation())
        .margin({ top: 12, bottom: 20 })
    }.width('100%').height('100%')
  }
  @Builder private sectionTitle(title: ResourceStr) {
    Text(title).fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
      .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%').height(42)
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
  }
  @Builder private creationDetails() {
    Scroll() {
      Column() {
        this.sectionTitle($r('app.string.os_group_name'))
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            Stack() {
              if (this.groupAvatarPreview || this.groupAvatar) { OsTeamAvatar({ avatar: this.groupAvatarPreview || this.groupAvatar, avatarSize: 40 }) }
              else { OsIcon({ source: $r('app.media.os_camera'), iconSize: 24, tint: $r('app.color.os_text_primary') }) }
              if (this.avatarBusy) { LoadingProgress().width(20).height(20).color($r('app.color.os_link')).hitTestBehavior(HitTestMode.None) }
            }.width(40).height(40)
          }.id('create-team-avatar').width(40).height(40).padding(0).borderRadius(20)
            .backgroundColor($r('app.color.os_surface')).accessibilityText($r('app.string.os_group_avatar'))
            .enabled(!this.submitting && !this.avatarBusy).onClick(() => this.pickAvatar())
          TextInput({ text: this.groupName, placeholder: $r('app.string.os_create_group_name_optional') })
            .id('create-team-name').layoutWeight(1).height(40).fontSize(16).fontColor($r('app.color.os_text_primary'))
            .placeholderColor($r('app.color.os_text_tertiary')).backgroundColor($r('app.color.os_surface'))
            .borderRadius(20).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
            .maxLength(30).enterKeyType(EnterKeyType.Done)
            .enabled(!this.submitting).onChange(value => this.groupName = value)
            .onSubmit(() => this.getUIContext().getFocusController().clearFocus())
          OsInputClearButton({ active: this.groupName.length > 0, onClear: () => { this.groupName = '' } })
            .margin({ end: LengthMetrics.vp(6) })
        }.width('100%').direction(this.ui.direction).margin({ top: 12, bottom: 24 })
        this.sectionTitle($r('app.string.os_create_members_count', (this.selected.length + 1).toString()))
        GridRow({ columns: 5, gutter: { x: 8, y: 16 } }) {
          ForEach([this.state.currentAccountId].concat(this.selected), (id: string) => {
            GridCol() {
              Column({ space: 6 }) {
                OsAvatar({ accountId: id, name: this.state.avatarName(id), avatar: this.state.avatar(id), avatarSize: 44 })
                Text(this.state.name(id)).fontSize(14).lineHeight(20).fontColor($r('app.color.os_text_primary'))
                  .width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
              }.width('100%')
            }
          }, (id: string) => id)
        }.width('100%').direction(this.ui.direction).margin({ top: 16 })
      }.width('100%').padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16), bottom: LengthMetrics.vp(32) })
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
  }
  updateWindowSurface(): void {
    if (!this.activePage) { return }
    OsWindowSurface.shared.show(this.surfaceId, OsWindowSurfaceKind.Plain,
      $r('app.color.os_background'))
  }
  private hidePage(): void {
    if (this.avatarPickerOpen) { return }
    this.activePage = false
    this.avatarGeneration++
    this.avatarBusy = false
    this.groupAvatarPreview = ''
    OsWindowSurface.shared.hide(this.surfaceId)
  }
  aboutToDisappear(): void { this.avatarPickerOpen = false; this.hidePage() }
  @Monitor('state.currentAccountId')
  accountChanged(): void {
    this.selected = []; this.query = ''; this.groupName = ''; this.groupAvatar = ''; this.step = 'members'; this.selectedMode = false
    this.avatarGeneration++; this.avatarBusy = false; this.groupAvatarPreview = ''; this.avatarPickerOpen = false
  }
  build() {
    NavDestination() {
      Stack() {
        Column() {
          this.header()
          Stack() {
            if (this.step === 'details') {
              Column() { this.creationDetails() }.width('100%').height('100%')
                .transition(TransitionEffect.move(this.ui.direction === Direction.Rtl ? TransitionEdge.START : TransitionEdge.END).combine(TransitionEffect.OPACITY))
            } else {
              Column() { this.memberPicker() }.width('100%').height('100%')
                .transition(TransitionEffect.move(this.ui.direction === Direction.Rtl ? TransitionEdge.END : TransitionEdge.START).combine(TransitionEffect.OPACITY))
            }
          }.layoutWeight(1).width('100%').clip(true)
        }.width('100%').height('100%')
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).backgroundColor($r('app.color.os_background'))
      .onReady(context => {
        this.pathStack = context.pathStack
        this.defaultAvatar = randomTeamAvatar()
        this.state.onLoadContacts()
        this.refreshFriends()
      }).onWillShow(() => { this.activePage = true; this.updateWindowSurface() })
      .onShown(() => { this.activePage = true; this.updateWindowSurface() })
      .onHidden(() => this.hidePage()).onBackPressed(() => {
        if (this.submitting || this.selectedMode || this.step === 'details') { this.back(); return true }
        return false
      })
  }
}
