import { LengthMetrics } from '@kit.ArkUI'
import { pasteboard } from '@kit.BasicServicesKit'
import { V2NIMFriend, V2NIMFriendAddApplication, V2NIMFriendAddApplicationStatus, V2NIMUserUpdateParams,
  V2NIMTeamJoinActionInfo, V2NIMTeamJoinActionStatus, V2NIMTeamJoinActionType } from '@nimsdk/base'
import { OsMetrics, OsUiState, OsEdgeGlass, OsPageHeader, OsSearchField, OsAvatar, OsIcon, OsEmpty,
  OsCapabilities, OsWindowSurface, OsWindowSurfaceKind, OsProfileBackground, RouteNames, ChatCore, ChatRouteParams, osPersonSearch } from '@nimkit-overseas/chat_core_os'
import { ContactState, ContactRouteParams } from '../state/ContactState'
import { IdentitySearchPage } from './IdentitySearchPage'
import { ContactProfilePage as ContactInfoPage } from './ContactProfilePage'
import { ContactDataSource } from '../state/ContactDataSource'
import { ContactSectionRow } from '../view/ContactSectionRows'
import { ContactIndexSnapshot, ContactIndexStrategy } from '../view/ContactIndex'
import { createContactIndexStrategy } from '../view/ContactIndexNative'
import { resolveContactOnline } from '../view/ContactPresence'
import { openContactProfile, openProfileChat } from '../view/ProfileNavigation'
import { ContactHeader, ContactPersonRow, ContactField, ContactPrimaryButton,
  ContactSharedContent, ContactSectionTitle, ContactContentRow, ContactActionPill, ContactIdentity, ContactListEmpty } from '../view/ContactWidgets'
import { friendApplicationStatus, teamApplicationStatus } from '../view/ContactApplicationStatus'

@ComponentV2
export struct ContactsPage {
  @Param pathStack: NavPathStack = new NavPathStack()
  @Param contentBottom: number = OsMetrics.contentBottom
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local query: string = ''
  private scroller: Scroller = new Scroller()
  @Local alphabet: string[] = []
  @Local selectedLetter: number = 0
  @Local railAvailableHeight: number = 600
  @Computed get alphabetHeight(): number { return Math.max(16, Math.min(this.alphabet.length * 16, this.railAvailableHeight)) }
  private indexStrategy?: ContactIndexStrategy
  private indexLanguage: string = ''
  private indexSnapshot?: ContactIndexSnapshot<V2NIMFriend>
  private indexDiagnostic: string = ''
  private observedAccount: string = ''
  private observedProfiles: Map<string, number> = new Map()
  private observingProfiles: Set<string> = new Set()
  private presenceEpoch: number = 0
  private friends: ContactDataSource<ContactSectionRow<V2NIMFriend>> = new ContactDataSource<ContactSectionRow<V2NIMFriend>>()
  private friendRowKey(row: ContactSectionRow<V2NIMFriend>): string {
    return `${row.item.accountId}:${row.section}:${row.startsSection}:` +
      `${this.state.name(row.item.accountId)}:${this.state.avatar(row.item.accountId)}`
  }
  @Local friendCount: number = 0
  @Local headerHeight: number = 124
  @Monitor('state.friends', 'state.users', 'state.blockedAccountIds', 'query', 'ui.language')
  refreshFriends(): void {
    if (!this.indexStrategy || this.indexLanguage !== this.ui.language) {
      this.indexLanguage = this.ui.language
      this.indexStrategy = createContactIndexStrategy(this.ui.language)
    }
    const names: Map<string, string> = new Map()
    const filtered = this.state.friends.filter((friend: V2NIMFriend): boolean => {
      if ((this.state.blockedAccountIds ?? []).includes(friend.accountId)) { return false }
      const match = osPersonSearch(friend.accountId, this.query, this.state.user(friend.accountId), friend, undefined,
        friend.accountId === this.state.currentAccountId)
      names.set(friend.accountId, match.primaryText)
      return match.matches
    })
    const snapshot = this.indexStrategy.project(filtered, friend => names.get(friend.accountId) ?? friend.accountId, friend => friend.accountId)
    this.indexSnapshot = snapshot
    this.alphabet = snapshot.rail
    this.friends.replace(snapshot.rows, row => this.friendRowKey(row))
    this.friendCount = snapshot.rows.length
    const diagnostic = snapshot.diagnostics.join(',')
    if (diagnostic && diagnostic !== this.indexDiagnostic) { console.warn('NovaChatContactIndex', diagnostic) }
    this.indexDiagnostic = diagnostic
  }
  @Monitor('state.currentAccountId')
  resetPresence(): void {
    if (this.observedAccount !== this.state.currentAccountId) {
      this.observedAccount = this.state.currentAccountId
      this.observedProfiles.clear()
      this.observingProfiles.clear()
      this.presenceEpoch++
    }
  }
  private observePresence(accountId: string): void {
    this.resetPresence()
    if (!this.observedAccount || accountId === this.observedAccount || this.observingProfiles.has(accountId)) { return }
    if (resolveContactOnline(this.state.userStatuses, accountId) !== undefined) { return }
    const now = Date.now()
    const attempted = this.observedProfiles.get(accountId)
    if (attempted !== undefined && now - attempted < 30000) { return }
    // State会吞掉订阅失败；未知状态下再次可见允许限频重试，不能永久标记成功。
    this.observedProfiles.set(accountId, now)
    this.observingProfiles.add(accountId)
    const epoch = this.presenceEpoch
    this.state.onObservePresence(accountId).catch(() => {}).finally(() => {
      if (epoch === this.presenceEpoch) { this.observingProfiles.delete(accountId) }
    })
  }
  private jump(letter: string): void {
    const index = this.indexSnapshot?.jumpIndex(letter, this.query.trim().length === 0 ? 4 : 0) ?? -1
    if (index >= 0) { this.selectedLetter = this.alphabet.indexOf(letter); this.scroller.scrollToIndex(index, false, ScrollAlign.START) }
  }
  private syncAlphabet(): void {
    try {
      // 列表绘制延伸到玻璃下；使用真正露出的第一行，不能拿被页头盖住的start索引。
      const index = this.scroller.getItemIndex(1, this.headerHeight + 1)
      const offset = this.query.trim().length === 0 ? 4 : 0
      if (index < offset) { this.selectedLetter = 0; return }
      const row = this.friends.getData(index - offset)
      if (row) { this.selectedLetter = Math.max(0, this.alphabet.indexOf(row.section)) }
    } catch (_) { /* 控制器未绑定的首帧不更新索引。 */ }
  }
  @Builder private entry(title: Resource, icon: Resource, color: ResourceColor, route: string) {
    Row({ space: 12 }) {
      Stack() { OsIcon({ source: icon, iconSize: 24, tint: $r('app.color.os_on_control') }) }
        .width(40).height(40).borderRadius(20).backgroundColor(color)
      Text(title).fontSize(16).fontColor($r('app.color.os_text_primary'))
        .direction(this.ui.direction).textAlign(TextAlign.Start).layoutWeight(1)
      if (route === RouteNames.NEW_CONTACTS && this.state.friendApplicationUnreadCount > 0) {
        Text(this.state.friendApplicationUnreadCount > 99 ? '99+' : this.state.friendApplicationUnreadCount.toString()).fontSize(12).fontColor($r('app.color.os_on_control'))
          .constraintSize({ minWidth: 20 }).height(20).textAlign(TextAlign.Center).borderRadius(10)
          .padding({ start: LengthMetrics.vp(4), end: LengthMetrics.vp(4) }).backgroundColor($r('app.color.os_danger'))
      }
    }.direction(this.ui.direction).height(64).width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(28) })
      .onClick(() => this.pathStack.pushPathByName(route, new ContactRouteParams()))
  }
  build() {
    Stack({ alignContent: Alignment.Top }) {
      Stack({ alignContent: Alignment.End }) {
        List({ scroller: this.scroller }) {
          if (this.query.trim().length === 0) {
            ListItem() { this.entry($r('app.string.os_contact_entry_new_label'), $r('app.media.os_contact_entry_new'), $r('app.color.os_contact_new_action'), RouteNames.ADD_FRIEND) }
            ListItem() { this.entry($r('app.string.os_contact_entry_group_label'), $r('app.media.os_contact_entry_group'), $r('app.color.os_contact_groups_action'), RouteNames.MY_GROUPS) }
            ListItem() { this.entry($r('app.string.os_contact_entry_verification_label'), $r('app.media.os_contact_entry_verification'), $r('app.color.os_contact_verification_action'), RouteNames.NEW_CONTACTS) }
            ListItem() { this.entry($r('app.string.os_contact_entry_blocked_label'), $r('app.media.os_contact_entry_block'), $r('app.color.os_contact_blocked_action'), RouteNames.BLOCK_LIST) }
          }
          LazyForEach(this.friends, (row: ContactSectionRow<V2NIMFriend>) => {
            ListItem() {
              Column() {
                if (row.startsSection) {
                  Text(row.section).fontSize(12).fontColor($r('app.color.os_contact_index'))
                    .height(32).width('calc(100% - 40vp)')
                    .direction(this.ui.direction).textAlign(TextAlign.Start)
                    .margin({ top: LengthMetrics.vp(12), start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
                    .border({ width: { bottom: 1 }, color: $r('app.color.os_border') })
                }
                ContactPersonRow({ accountId: row.item.accountId, name: this.state.name(row.item.accountId), avatarName: this.state.avatarName(row.item.accountId), avatar: this.state.avatar(row.item.accountId),
                  query: this.query, secondaryText: osPersonSearch(row.item.accountId, this.query, this.state.user(row.item.accountId), row.item,
                    undefined, row.item.accountId === this.state.currentAccountId).secondaryText,
                  online: resolveContactOnline(this.state.userStatuses, row.item.accountId) === true,
                  offline: resolveContactOnline(this.state.userStatuses, row.item.accountId) === false,
                  onPress: () => openContactProfile(this.pathStack, RouteNames.CONTACT_INFO, new ContactRouteParams(row.item.accountId)) })
                  .onVisibleAreaChange([0], (visible: boolean, ratio: number) => {
                    if (visible && ratio > 0) { this.observePresence(row.item.accountId) }
                  })
                Divider().color($r('app.color.os_border')).strokeWidth(1).margin({ start: LengthMetrics.vp(72), end: LengthMetrics.vp(20) })
              }
            }
          }, (row: ContactSectionRow<V2NIMFriend>) => this.friendRowKey(row))
          if (this.friendCount === 0) {
            ListItem() {
              OsEmpty({ title: this.state.failed ? $r('app.string.os_load_failed') : $r('app.string.os_empty_contacts'),
                loading: this.state.loading, retry: this.state.failed, onRetry: () => this.state.onLoadContacts?.() })
            }.height(220)
          }
        }.width('100%').height('100%').contentStartOffset(this.headerHeight)
          .contentEndOffset(this.contentBottom).scrollBar(BarState.Off).cachedCount(5)
          .onScrollIndex(() => this.syncAlphabet())
        Column() {
          AlphabetIndexer({ arrayValue: this.alphabet, selected: this.selectedLetter })
            .width(24).height(this.alphabetHeight).itemSize(16).font({ size: 12 })
            .alignStyle(this.ui.direction === Direction.Rtl ? IndexerAlign.Left : IndexerAlign.Right, 8)
            .popupPosition({ y: Math.max(0, (this.alphabetHeight - 48) / 2) })
            .color($r('app.color.os_contact_index')).selectedColor($r('app.color.os_link'))
            .selectedBackgroundColor($r('app.color.os_surface')).usingPopup(true)
            .onSelect((index: number) => { if (index >= 0 && index < this.alphabet.length) { this.jump(this.alphabet[index]) } })
        }.height('100%').width(24).padding({ top: this.headerHeight, bottom: this.contentBottom })
          .justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.Default)
          .onAreaChange((_old: Area, area: Area) => {
            const height = Number(area.height) - this.headerHeight - this.contentBottom
            if (height > 0 && height !== this.railAvailableHeight) { this.railAvailableHeight = height }
          })
      }.direction(this.ui.direction).height('100%').width('100%')
      Stack() {
        OsEdgeGlass().width('100%').height('100%')
        Column() {
          OsPageHeader({ title: $r('app.string.os_contacts'), titleInset: 20, titleColor: $r('app.color.os_profile_sign'),
            actionIcon: $r('app.media.os_contacts_add_header'),
            actionLabel: $r('app.string.os_add_friend'), onAction: () => this.pathStack.pushPathByName(RouteNames.ADD_FRIEND, new ContactRouteParams()) })
          Row() {
            OsSearchField({ value: this.query, dismissKeyboardOnClear: true, placeholder: $r('app.string.os_search'), onChange: value => this.query = value })
          }.padding({ start: LengthMetrics.vp(OsMetrics.pageInset), end: LengthMetrics.vp(OsMetrics.pageInset), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(12) }).width('100%')
        }.width('100%').onAreaChange((_old: Area, area: Area) => {
          const height = Number(area.height)
          if (height > 0 && height !== this.headerHeight) { this.headerHeight = height }
        })
      }.width('100%').height(this.headerHeight)
    }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
    .onAppear(() => { this.refreshFriends(); this.state.onLoadContacts?.(); this.state.onLoadApplicationUnread() })
  }
}


@ComponentV2
struct ContactUtilityPage {
  @Param kind: string = ''
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local accountId: string = ''
  @Local field: string = ''
  @Local draft: string = ''
  @Local blockQuery: string = ''
  @Local blockSelected: string[] = []
  @Local blocking: boolean = false
  @Local blockChoiceCount: number = 0
  @Local requestTab: number = 0
  @Local editOpen: boolean = false
  @Local editField: string = ''
  @Local editDraft: string = ''
  @Local editBusy: boolean = false
  private blockChoices: ContactDataSource<V2NIMFriend> = new ContactDataSource<V2NIMFriend>()
  @Monitor('state.friends', 'state.users', 'state.blockedAccountIds', 'blockQuery')
  refreshBlockChoices(): void {
    if (this.kind !== 'block_select') { return }
    const choices = this.state.sortedFriends(this.blockQuery).filter(friend => friend.accountId !== this.state.currentAccountId && !this.state.blockedAccountIds.includes(friend.accountId))
    this.blockChoices.replace(choices)
    this.blockChoiceCount = choices.length
  }

  private pendingFriendRequestCount(): number {
    return this.state.friendApplications.filter(application =>
      application.recipientAccountId === this.state.currentAccountId &&
      application.status === V2NIMFriendAddApplicationStatus.V2NIM_FRIEND_ADD_APPLICATION_STATUS_INIT).length
  }
  private title(): Resource {
    if (this.kind === 'requests') {
      const pending = this.pendingFriendRequestCount()
      return pending > 0 ? $r('app.string.os_friend_requests_count', pending.toString()) :
        $r('app.string.os_friend_requests')
    }
    if (this.kind === 'blocked') { return $r('app.string.os_block_list') }
    if (this.kind === 'block_select') { return $r('app.string.os_select_contacts_count', this.blockSelected.length.toString()) }
    if (this.kind === 'mine') { return $r('app.string.os_my_profile') }
    return this.fieldTitle(this.field)
  }
  private fieldTitle(field: string): Resource {
    if (field === 'alias') { return $r('app.string.os_remark') }
    if (field === 'name') { return $r('app.string.os_name') }
    if (field === 'sign') { return $r('app.string.os_signature') }
    if (field === 'mobile') { return $r('app.string.os_phone') }
    if (field === 'email') { return $r('app.string.os_email') }
    if (field === 'birthday') { return $r('app.string.os_birthday') }
    if (field === 'gender') { return $r('app.string.os_gender') }
    return $r('app.string.os_signature')
  }
  private fieldMaxLength(field: string): number {
    if (field === 'sign') { return 256 }
    if (field === 'mobile') { return 32 }
    if (field === 'email') { return 64 }
    if (field === 'birthday') { return 32 }
    return 64
  }
  private fieldInputType(field: string): InputType {
    if (field === 'mobile') { return InputType.PhoneNumber }
    if (field === 'email') { return InputType.Email }
    return InputType.Normal
  }
  private genderValue(): string {
    const gender = this.state.user(this.state.currentAccountId)?.gender
    return gender === undefined ? '' : gender.toString()
  }
  private genderLabel(): ResourceStr {
    const gender = this.state.user(this.state.currentAccountId)?.gender
    if (gender === 1) { return $r('app.string.os_gender_male') }
    if (gender === 2) { return $r('app.string.os_gender_female') }
    return gender === undefined ? '' : $r('app.string.os_gender_other')
  }
  private openEdit(field: string): void {
    if (field === 'birthday') { this.pickBirthday(); return }
    const user = this.state.user(this.state.currentAccountId)
    this.editField = field
    if (field === 'name') { this.editDraft = user?.name ?? '' }
    else if (field === 'sign') { this.editDraft = user?.sign ?? '' }
    else if (field === 'mobile') { this.editDraft = user?.mobile ?? '' }
    else if (field === 'email') { this.editDraft = user?.email ?? '' }
    else { this.editDraft = this.genderValue() }
    this.editOpen = true
  }
  private canSaveEdit(): boolean {
    if (this.editBusy || this.state.busy) { return false }
    if (this.editField === 'name') { return this.editDraft.trim().length > 0 }
    if (this.editField === 'gender') { return this.editDraft.length > 0 }
    return true
  }
  private async saveEditField(): Promise<void> {
    if (!this.canSaveEdit()) { return }
    const params: V2NIMUserUpdateParams = {}
    if (this.editField === 'name') { params.name = this.editDraft.trim() }
    else if (this.editField === 'sign') { params.sign = this.editDraft }
    else if (this.editField === 'mobile') { params.mobile = this.editDraft.trim() }
    else if (this.editField === 'email') { params.email = this.editDraft.trim() }
    else if (this.editField === 'gender') { params.gender = Number(this.editDraft) }
    this.editBusy = true
    const saved = await this.state.onUpdateUser(params)
    this.editBusy = false
    if (saved && this.activePage) { this.editOpen = false }
  }
  private birthdayDate(): Date {
    const value = this.state.user(this.state.currentAccountId)?.birthday ?? ''
    const parts = value.split('-')
    if (parts.length === 3) {
      const year = Number(parts[0])
      const month = Number(parts[1])
      const day = Number(parts[2])
      if (Number.isFinite(year) && Number.isFinite(month) && Number.isFinite(day)) {
        return new Date(year, month - 1, day)
      }
    }
    return new Date()
  }
  private birthdayText(value: Date): string {
    return `${value.getFullYear()}-${value.getMonth() + 1}-${value.getDate()}`
  }
  private pickBirthday(): void {
    if (this.state.busy) { return }
    this.getUIContext().showDatePickerDialog({
      start: new Date(1900, 0, 1), end: new Date(), selected: this.birthdayDate(),
      onDateAccept: (value: Date) => { this.state.onUpdateUser({ birthday: this.birthdayText(value) }) }
    })
  }
  private toggleBlocked(accountId: string): void {
    if (this.blocking) { return }
    if (this.blockSelected.includes(accountId)) { this.blockSelected = this.blockSelected.filter(id => id !== accountId) }
    else if (this.blockSelected.length < 10) { this.blockSelected = this.blockSelected.concat([accountId]) }
  }
  private async addBlocked(): Promise<void> {
    if (this.blocking || this.blockSelected.length === 0 || !this.activePage) { return }
    this.blocking = true
    const account = this.state.currentAccountId
    const selected = this.blockSelected.slice()
    try {
      for (const id of selected) {
        if (!this.activePage || account !== this.state.currentAccountId) { return }
        const saved = await this.state.onSetBlocked(id, true)
        if (!this.activePage || account !== this.state.currentAccountId) { return }
        if (saved) { this.blockSelected = this.blockSelected.filter(item => item !== id) }
      }
      if (this.activePage && this.blockSelected.length === 0) { this.pathStack.pop() }
    } finally { this.blocking = false }
  }
  private activePage: boolean = false
  private async save(): Promise<void> {
    if (this.field === 'alias') {
      const saved = await this.state.onSaveAlias(this.accountId, this.draft.trim())
      if (saved && this.activePage) { this.pathStack.pop() }
      return
    }
    const params: V2NIMUserUpdateParams = {}
    if (this.field === 'name') { params.name = this.draft.trim() }
    if (this.field === 'sign') { params.sign = this.draft }
    if (this.field === 'mobile') { params.mobile = this.draft.trim() }
    if (this.field === 'email') { params.email = this.draft.trim() }
    if (this.field === 'birthday') { params.birthday = this.draft.trim() }
    if (this.field === 'gender') { params.gender = Number(this.draft) }
    const saved = await this.state.onUpdateUser(params)
    if (saved && this.activePage) { this.pathStack.pop() }
  }
  private requestAccount(application: V2NIMFriendAddApplication): string {
    return application.applicantAccountId === this.state.currentAccountId ? application.recipientAccountId : application.applicantAccountId
  }
  private teamRequestAccount(application: V2NIMTeamJoinActionInfo): string {
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_APPLICATION) {
      return application.fromAccountId || application.operatorAccountId || ''
    }
    return application.operatorAccountId || application.fromAccountId || ''
  }
  private teamRequestName(application: V2NIMTeamJoinActionInfo): string {
    return this.state.team(application.teamId)?.name?.trim() || application.teamId
  }
  private teamRequestPending(application: V2NIMTeamJoinActionInfo): boolean {
    const me = this.state.currentAccountId
    if (!me || application.actionStatus !== V2NIMTeamJoinActionStatus.V2NIM_TEAM_JOIN_ACTION_STATUS_INIT) { return false }
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_APPLICATION) {
      return me !== (application.fromAccountId || application.operatorAccountId || '')
    }
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_INVITATION) {
      return application.targetAccountId ? application.targetAccountId === me : me !== application.operatorAccountId
    }
    return false
  }
  private teamActionText(application: V2NIMTeamJoinActionInfo): Resource {
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_INVITATION) {
      return $r('app.string.os_team_verify_invitation')
    }
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_ACCEPT_APPLICATION) {
      return $r('app.string.os_team_verify_accept_application')
    }
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_REJECT_APPLICATION) {
      return $r('app.string.os_team_verify_reject_application')
    }
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_ACCEPT_INVITATION) {
      return $r('app.string.os_team_verify_accept_invitation')
    }
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_REJECT_INVITATION) {
      return $r('app.string.os_team_verify_reject_invitation')
    }
    return $r('app.string.os_team_verify_application')
  }
  @Builder private teamRequest(application: V2NIMTeamJoinActionInfo) {
    Row({ space: 12 }) {
      Row({ space: 12 }) {
        OsAvatar({ accountId: this.teamRequestAccount(application), name: this.state.avatarName(this.teamRequestAccount(application)),
          avatar: this.state.avatar(this.teamRequestAccount(application)), avatarSize: 40 })
        Column({ space: 2 }) {
          Text(this.state.name(this.teamRequestAccount(application))).fontSize(15).lineHeight(20)
            .fontColor($r('app.color.os_text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
          Text(this.teamRequestName(application)).fontSize(12).lineHeight(16)
            .fontColor($r('app.color.os_text_secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
          Text(this.teamActionText(application)).fontSize(12).lineHeight(16)
            .fontColor($r('app.color.os_text_tertiary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
        }.direction(this.ui.direction).layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.direction(this.ui.direction).layoutWeight(1).onClick(() =>
        openContactProfile(this.pathStack, RouteNames.GROUP_PROFILE, new ContactRouteParams('', application.teamId)))
      if (this.teamRequestPending(application)) {
        ContactActionPill({ title: $r('app.string.os_confirm'), blue: true, compact: true, buttonEnabled: !this.state.busy,
          onPress: () => this.state.onTeamApplication?.(application, true) })
        Button({ type: ButtonType.Circle }) {
          OsIcon({ source: $r('app.media.os_close'), iconSize: 18, tint: $r('app.color.os_text_primary') })
        }.width(32).height(32).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.os_decline')).enabled(!this.state.busy)
          .onClick(() => this.state.onTeamApplication?.(application, false))
      } else {
        Text(teamApplicationStatus(application.actionStatus)).fontSize(12).fontColor($r('app.color.os_text_secondary'))
      }
    }.direction(this.ui.direction).width('100%').height(76)
      .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
  }
  @Builder private friendRequest(application: V2NIMFriendAddApplication) {
    Row({ space: 12 }) {
      Row({ space: 12 }) {
        OsAvatar({ accountId: this.requestAccount(application), name: this.state.avatarName(this.requestAccount(application)),
          avatar: this.state.avatar(this.requestAccount(application)), avatarSize: 40 })
        Column({ space: 3 }) {
          Text(this.state.name(this.requestAccount(application))).fontSize(16).lineHeight(22)
            .fontColor($r('app.color.os_text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
          Text($r('app.string.os_search_result_id', this.requestAccount(application))).fontSize(12).lineHeight(16)
            .fontColor($r('app.color.os_text_tertiary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
        }.direction(this.ui.direction).layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.direction(this.ui.direction).layoutWeight(1).onClick(() =>
        openContactProfile(this.pathStack, RouteNames.CONTACT_INFO, new ContactRouteParams(this.requestAccount(application))))
      if (application.status === V2NIMFriendAddApplicationStatus.V2NIM_FRIEND_ADD_APPLICATION_STATUS_INIT &&
        application.recipientAccountId === this.state.currentAccountId) {
        ContactActionPill({ title: $r('app.string.os_confirm'), blue: true, compact: true, buttonEnabled: !this.state.busy,
          onPress: () => this.state.onFriendApplication?.(application, true) })
        Button({ type: ButtonType.Circle }) {
          OsIcon({ source: $r('app.media.os_close'), iconSize: 18, tint: $r('app.color.os_text_primary') })
        }.width(32).height(32).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.os_decline')).enabled(!this.state.busy)
          .onClick(() => this.state.onFriendApplication?.(application, false))
      } else {
        Text(friendApplicationStatus(application.status)).fontSize(12).fontColor($r('app.color.os_text_secondary'))
      }
    }.direction(this.ui.direction).width('100%').height(64)
      .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
  }
  @Builder private requests() {
    List() {
      ForEach(this.state.friendApplications, (application: V2NIMFriendAddApplication) => {
        ListItem() { this.friendRequest(application) }
      }, (application: V2NIMFriendAddApplication): string =>
        `${application.applicantAccountId}:${application.recipientAccountId}:${application.status}:${application.timestamp}`)
      if (this.state.friendApplications.length === 0 || this.state.failed) {
        ListItem() { ContactListEmpty({ title: $r('app.string.os_no_requests'), loading: this.state.loading,
          failed: this.state.failed, onRetry: () => this.state.onLoadApplications() }) }.height(180)
      }
    }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
      .padding({ bottom: LengthMetrics.vp(24) })
  }
  @Builder private teamRequests() {
    List() {
      ForEach(this.state.teamApplications, (application: V2NIMTeamJoinActionInfo) => {
        ListItem() { this.teamRequest(application) }
      }, (application: V2NIMTeamJoinActionInfo): string =>
        `${application.teamId}:${application.operatorAccountId}:${application.actionType}:${application.actionStatus}:${application.timestamp}`)
      if (this.state.teamApplications.length === 0 || this.state.failed) {
        ListItem() { ContactListEmpty({ title: $r('app.string.os_team_verify_empty'), loading: this.state.loading,
          failed: this.state.failed, onRetry: () => this.state.onLoadApplications() }) }.height(180)
      }
    }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
      .padding({ bottom: LengthMetrics.vp(24) })
  }
  @Builder private requestTabBuilder(index: number, name: ResourceStr) {
    Column() {
      Text(name).height(18).fontSize(14)
        .fontWeight(this.requestTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.requestTab === index ? $r('app.color.os_link') : $r('app.color.os_text_primary'))
        .margin({ top: LengthMetrics.vp(10), bottom: LengthMetrics.vp(10) })
      Divider().strokeWidth(2).color($r('app.color.os_link')).opacity(this.requestTab === index ? 1 : 0)
    }.width('100%').height(40).backgroundColor($r('app.color.os_background'))
  }
  @Builder private requestTabs() {
    Tabs({ index: this.requestTab, barPosition: BarPosition.Start }) {
      TabContent() {
        Column() { this.requests() }.width('100%').height('100%')
      }.tabBar(this.requestTabBuilder(0, $r('app.string.os_verify_tab_friend')))
      TabContent() {
        Column() { this.teamRequests() }.width('100%').height('100%')
      }.tabBar(this.requestTabBuilder(1, $r('app.string.os_verify_tab_group')))
    }.width('100%').layoutWeight(1).barHeight(40).barMode(BarMode.Fixed).backgroundColor($r('app.color.os_background'))
      .onChange((index: number) => { this.requestTab = index })
  }
  @Builder private blockSelectedArea() {
    if (this.kind === 'block_select' && this.blockSelected.length > 0) {
      Column() {
        List() {
          ForEach(this.blockSelected, (id: string) => {
            ListItem() {
              OsAvatar({ accountId: id, name: this.state.avatarName(id), avatar: this.state.avatar(id), avatarSize: 36 })
            }.width(52).height(52).onClick(() => this.toggleBlocked(id))
          }, (id: string) => id)
        }.listDirection(Axis.Horizontal).scrollBar(BarState.Off).width('100%').height(52)
          .padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
        Divider().color($r('app.color.os_border')).strokeWidth(0.5)
      }.width('100%').backgroundColor($r('app.color.os_background'))
    }
  }
  @Builder private blockSelector() {
    Row() {
      OsSearchField({ value: this.blockQuery, placeholder: $r('app.string.os_search'), onChange: value => this.blockQuery = value })
    }.width('100%').padding(16)
    List() {
      LazyForEach(this.blockChoices, (friend: V2NIMFriend) => {
        ListItem() {
          ContactPersonRow({ accountId: friend.accountId, name: this.state.name(friend.accountId), avatarName: this.state.avatarName(friend.accountId),
            query: this.blockQuery, secondaryText: osPersonSearch(friend.accountId, this.blockQuery, this.state.user(friend.accountId), friend).secondaryText,
            avatar: this.state.avatar(friend.accountId), selectable: true, selected: this.blockSelected.includes(friend.accountId),
            onPress: () => this.toggleBlocked(friend.accountId) })
        }.enabled(!this.blocking && (this.blockSelected.includes(friend.accountId) || this.blockSelected.length < 10))
      }, (friend: V2NIMFriend) => friend.accountId)
      if (this.blockChoiceCount === 0) {
        ListItem() { ContactListEmpty({ title: $r('app.string.os_empty_contacts'), loading: this.state.loading,
          failed: this.state.failed, onRetry: () => this.state.onLoadContacts() }) }.height(180)
      }
    }.width('100%').layoutWeight(1).cachedCount(5).scrollBar(BarState.Off)
  }
  @Builder private blockedContacts() {
    List() {
      ForEach(this.state.blockedAccountIds, (id: string) => {
        ListItem() {
          Column() {
            Row({ space: 8 }) {
              ContactPersonRow({ accountId: id, name: this.state.name(id), avatarName: this.state.avatarName(id), avatar: this.state.avatar(id),
                onPress: () => openContactProfile(this.pathStack, RouteNames.CONTACT_INFO, new ContactRouteParams(id)) }).layoutWeight(1)
              ContactActionPill({ title: $r('app.string.os_unblock'), buttonEnabled: !this.state.busy,
                onPress: () => this.state.onSetBlocked?.(id, false) })
            }.direction(this.ui.direction).width('100%').padding({ end: LengthMetrics.vp(16) })
            Divider().color($r('app.color.os_border')).strokeWidth(0.5).margin({ start: LengthMetrics.vp(68), end: LengthMetrics.vp(16) })
          }.width('100%')
        }
      }, (id: string) => id)
      if (this.state.blockedAccountIds.length === 0 || this.state.failed) {
        ListItem() { ContactListEmpty({ title: $r('app.string.os_no_blocked'), loading: this.state.loading,
          failed: this.state.failed, onRetry: () => this.state.onLoadBlocked() }) }.height(180)
      }
    }.width('100%').layoutWeight(1).scrollBar(BarState.Off).padding({ top: 16, bottom: 24 })
  }
  @Builder private ownProfile() {
    Scroll() {
      Column({ space: 20 }) {
        ContactIdentity({ accountId: this.state.currentAccountId, name: this.state.name(this.state.currentAccountId),
          avatarName: this.state.avatarName(this.state.currentAccountId), avatar: this.state.avatar(this.state.currentAccountId),
          detail: this.state.currentAccountId, interactive: true,
          onPress: () => this.state.onPickUserAvatar(this.getUIContext().getHostContext()) })
        Column() {
          ContactSectionTitle({ title: $r('app.string.os_my_profile') })
          ContactContentRow({ title: $r('app.string.os_name'), detail: this.state.user(this.state.currentAccountId)?.name ?? '',
            onPress: () => this.openEdit('name') })
          ContactContentRow({ title: $r('app.string.os_signature'), detail: this.state.user(this.state.currentAccountId)?.sign ?? '',
            onPress: () => this.openEdit('sign') })
          ContactContentRow({ title: $r('app.string.os_phone'), detail: this.state.user(this.state.currentAccountId)?.mobile ?? '',
            onPress: () => this.openEdit('mobile') })
          ContactContentRow({ title: $r('app.string.os_email'), detail: this.state.user(this.state.currentAccountId)?.email ?? '',
            onPress: () => this.openEdit('email') })
          ContactContentRow({ title: $r('app.string.os_birthday'), detail: this.state.user(this.state.currentAccountId)?.birthday ?? '',
            onPress: () => this.openEdit('birthday') })
          ContactContentRow({ title: $r('app.string.os_gender'), detail: this.genderLabel(),
            onPress: () => this.openEdit('gender') })
        }.width('100%').padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
      }.width('100%').padding({ bottom: 32 })
    }.align(Alignment.Top).width('100%').layoutWeight(1).scrollBar(BarState.Off)
  }
  @Builder private genderOption(title: Resource, value: number) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        Text(title).fontSize(14).fontColor($r('app.color.os_text_primary')).layoutWeight(1)
          .direction(this.ui.direction).textAlign(TextAlign.Start).maxLines(2)
        Stack() {
          if (this.editDraft === value.toString()) {
            OsIcon({ source: $r('app.media.os_check'), iconSize: 14, tint: $r('app.color.os_on_selection') })
          }
        }.width(22).height(22).borderRadius(11)
          .backgroundColor(this.editDraft === value.toString() ? $r('app.color.os_selection') : Color.Transparent)
          .border({ width: 1, color: this.editDraft === value.toString() ? $r('app.color.os_selection') : $r('app.color.os_border') })
      }.direction(this.ui.direction).width('100%').height(56)
    }.width('100%').padding(0).borderRadius(0).backgroundColor(Color.Transparent)
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
      .onClick(() => { this.editDraft = value.toString() })
  }
  @Builder private profileEditSheet() {
    Column({ space: 12 }) {
      Text(this.fieldTitle(this.editField)).fontSize(20).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.os_text_primary')).direction(this.ui.direction).textAlign(TextAlign.Start)
        .width('100%').padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16), top: LengthMetrics.vp(12) })
      if (this.editField === 'gender') {
        Column() {
          this.genderOption($r('app.string.os_gender_other'), 0)
          this.genderOption($r('app.string.os_gender_male'), 1)
          this.genderOption($r('app.string.os_gender_female'), 2)
        }.width('100%').padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
      } else {
        ContactField({ title: this.fieldTitle(this.editField), value: this.editDraft,
          multiline: this.editField === 'sign', maxLength: this.fieldMaxLength(this.editField),
          inputType: this.fieldInputType(this.editField), onChange: value => this.editDraft = value })
      }
      Row({ space: 12 }) {
        ContactPrimaryButton({ title: $r('app.string.os_cancel'), buttonEnabled: !this.editBusy,
          onPress: () => { if (!this.editBusy) { this.editOpen = false } } }).layoutWeight(1)
        ContactPrimaryButton({ title: $r('app.string.os_save'), blue: true, buttonEnabled: this.canSaveEdit(),
          onPress: () => { this.saveEditField() } }).layoutWeight(1)
      }.direction(this.ui.direction).width('100%')
        .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16), bottom: LengthMetrics.vp(12) })
    }.direction(this.ui.direction).width('100%').padding({ bottom: LengthMetrics.vp(12) })
  }
  @Builder private formPage() {
    Scroll() {
      Column({ space: 20 }) {
        ContactField({ title: this.title(), value: this.draft,
          multiline: this.kind === 'edit' && this.field === 'sign',
          maxLength: this.fieldMaxLength(this.field), inputType: this.fieldInputType(this.field),
          onChange: value => this.draft = value })
      }.width('100%').padding({ bottom: 24 })
    }.align(Alignment.Top).layoutWeight(1).width('100%').scrollBar(BarState.Off)
  }
  build() {
    NavDestination() {
      Column() {
        ContactHeader({ title: this.title(), centered: this.kind === 'requests',
          showAction: this.kind === 'edit' || this.kind === 'blocked' || this.kind === 'block_select',
          action: this.kind === 'block_select' ? $r('app.string.os_done') : this.kind === 'blocked' ? $r('app.string.os_add_contacts') : $r('app.string.os_save'),
          actionIcon: this.kind === 'blocked' ? $r('app.media.os_plus') : undefined,
          actionEnabled: !this.state.busy && !this.blocking && (this.kind !== 'block_select' || this.blockSelected.length > 0) && (this.field !== 'name' || this.draft.trim().length > 0),
          onBack: () => this.pathStack.pop(), onAction: () => {
            if (this.kind === 'blocked') { this.pathStack.pushPathByName(RouteNames.BLOCK_SELECT, new ContactRouteParams()) }
            else if (this.kind === 'block_select') { this.addBlocked() }
            else { this.save() }
          } })
        if (this.kind === 'requests') { this.requestTabs() }
        else if (this.kind === 'blocked') { this.blockedContacts() }
        else if (this.kind === 'block_select') { this.blockSelectedArea(); this.blockSelector() }
        else if (this.kind === 'mine') { this.ownProfile() }
        else { this.formPage() }
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
        .bindSheet(this.kind === 'mine' && this.editOpen, this.profileEditSheet, { height: SheetSize.FIT_CONTENT,
          preferType: SheetType.BOTTOM, dragBar: false, showClose: false, radius: { topLeft: 20, topRight: 20 },
          backgroundColor: $r('app.color.os_background'), maskColor: $r('app.color.os_conversation_delete_mask'),
          onDisappear: () => { this.editOpen = false } })
    }.hideTitleBar(true).onReady(context => {
      this.pathStack = context.pathStack
      const params = context.pathInfo.param as ContactRouteParams
      this.accountId = params?.accountId ?? this.state.currentAccountId
      this.field = params?.field ?? ''
      if (this.kind === 'edit') {
        const user = this.state.user(this.accountId)
        if (this.field === 'alias') { this.draft = this.state.friend(this.accountId)?.alias ?? '' }
        else if (this.field === 'name') { this.draft = user?.name ?? '' }
        else if (this.field === 'sign') { this.draft = user?.sign ?? '' }
        else if (this.field === 'mobile') { this.draft = user?.mobile ?? '' }
        else if (this.field === 'email') { this.draft = user?.email ?? '' }
        else if (this.field === 'birthday') { this.draft = user?.birthday ?? '' }
        else { this.draft = this.genderValue() }
      }
      if (this.kind === 'requests') { this.state.onLoadApplications(true) }
      if (this.kind === 'blocked') { this.state.onLoadBlocked?.() }
      if (this.kind === 'block_select') { this.state.onLoadContacts(); this.refreshBlockChoices() }
      if (this.kind === 'mine') { this.state.onLoadProfile(this.state.currentAccountId) }
    }).onShown(() => this.activePage = true).onHidden(() => this.activePage = false)
  }
}

@Builder export function ContactInfoBuilder() { ContactInfoPage() }
@Builder export function AddFriendBuilder() { IdentitySearchPage({ kind: 'user' }) }
@Builder export function NewContactsBuilder() { ContactUtilityPage({ kind: 'requests' }) }
@Builder export function BlockSelectBuilder() { ContactUtilityPage({ kind: 'block_select' }) }
@Builder export function BlockListBuilder() { ContactUtilityPage({ kind: 'blocked' }) }
@Builder export function MineInfoBuilder() { ContactUtilityPage({ kind: 'mine' }) }
@Builder export function EditUserBuilder() { ContactUtilityPage({ kind: 'edit' }) }
