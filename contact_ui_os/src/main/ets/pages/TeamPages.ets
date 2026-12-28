import { compareTeamMembers } from '../view/TeamMemberOrder'
import { CreateTeamPage } from './CreateTeamPage'
import { ContactProfilePage } from './ContactProfilePage'
import { LengthMetrics } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'
import { camera, cameraPicker } from '@kit.CameraKit'
import { osMemberCount } from '@nimkit-overseas/chat_core_os'
import { V2NIMUser, V2NIMTeam, V2NIMTeamMember, V2NIMFriend, V2NIMTeamMemberRole,
  V2NIMTeamJoinMode, V2NIMTeamAgreeMode, V2NIMTeamInviteMode, V2NIMTeamUpdateInfoMode,
  V2NIMTeamChatBannedMode, V2NIMUpdateTeamInfoParams, V2NIMTeamType } from '@nimsdk/base'
import { OsUiState, osIsDiscussionTeam, osJoinedTeams, osPersonSearch, OsPersonSearchResult, OsSearchName, OsWindowSurface, OsWindowSurfaceKind, OsProfileBackground, OsProfileChrome, OsAvatar, OsTeamAvatar, OsIcon, OsGlassButton, OsSettingRow, OsSearchField, OsEmpty, RouteNames, ChatCore, ChatRouteParams } from '@nimkit-overseas/chat_core_os'
import { ContactState, ContactRouteParams } from '../state/ContactState'
import { IdentitySearchPage } from './IdentitySearchPage'
import { profileBackTitle, openProfileChat, openContactProfile } from '../view/ProfileNavigation'
import { ContactDataSource } from '../state/ContactDataSource'
import { ContactSectionRow } from '../view/ContactSectionRows'
import { ContactIndexStrategy } from '../view/ContactIndex'
import { createContactIndexStrategy } from '../view/ContactIndexNative'
import { TeamSection, TeamSetting, TeamProfileIdentity, TeamIntro, TeamMemberStrip, TeamMemberRow, TeamChoiceRow } from '../view/TeamWidgets'
import { TeamAvatarPanel } from '../view/TeamAvatarPanel'
import { pickTeamAvatarPhoto, uploadTeamAvatarUri } from '../view/TeamAvatarUpload'
import { TeamConversationSettings } from '../view/TeamConversationSettings'
import { TeamRuleSelection } from '../view/TeamRuleSelection'
import { TeamRuleSwitch } from '../view/TeamRuleSwitch'
import { TeamRuleChoice } from '../view/TeamRuleChoice'
import { teamConversationId } from '../view/TeamConversationId'
import { ContactHeader, ContactField, ContactPrimaryButton,
  ContactSectionTitle, ContactReadOnlyRow, ContactActionPill, ContactIdentity, ContactListEmpty } from '../view/ContactWidgets'

@ComponentV2
struct TeamPage {
  @Local groupOwner: V2NIMUser | undefined = undefined
  private ownerGeneration: number = 0
  private surfaceId: number = OsWindowSurface.allocate()
  private profileScroller: Scroller = new Scroller()
  @Local compactGroupHeader: boolean = false
  @Param kind: string = ''
  private isDiscussion(): boolean { return osIsDiscussionTeam(this.state.team(this.teamId)) }
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local teamId: string = ''
  @Local accountId: string = ''
  @Local field: string = ''
  @Local mode: string = ''
  @Local query: string = ''
  @Local backTitle: ResourceStr = $r('app.string.os_contacts')
  @Local draft: string = ''
  @Local selected: string[] = []
  @Local selectedMode: boolean = false
  @Local showMenu: boolean = false
  @Local avatarPreview: string = ''
  private avatarPreviewUrl: string = ''
  @Local showAvatar: boolean = false
  @Local avatarEditing: boolean = false
  @Local showAvatarSheet: boolean = false
  @Local avatarBusy: boolean = false
  @Local removeSheetOpen: boolean = false
  @Local permissionSheetField: string = ''
  @Local removeName: string = ''
  private removeTeamId: string = ''
  private removeAccountId: string = ''
  private removeKind: string = 'member'
  @Local conversationSettings: TeamConversationSettings = new TeamConversationSettings()
  @Local rules: TeamRuleSelection = new TeamRuleSelection()
  @Local groupInfoLoading: boolean = true
  @Local groupSeen: boolean = false
  private groupInfoGeneration: number = 0
  @Monitor('state.teams', 'teamId')
  rememberGroupAvailability(): void {
    if (this.state.team(this.teamId)?.isValidTeam) { this.groupSeen = true }
    const team = this.state.team(this.teamId)
    if (this.avatarPreview && team?.avatar !== this.avatarPreviewUrl) { this.avatarPreview = '' }
    if (team) {
      this.rules.reconcile('joinMode', team.joinMode)
      this.rules.reconcile('inviteMode', team.inviteMode)
      this.rules.reconcile('updateInfoMode', team.updateInfoMode)
      this.rules.reconcile('agreeMode', team.agreeMode)
      this.rules.reconcile('chatBannedMode', team.chatBannedMode)
    }
  }
  private selectRule(field: string, value: number, params: V2NIMUpdateTeamInfoParams): void {
    if (this.state.busy) { return }
    this.rules.choose(field, value, () => this.state.onUpdateTeam(this.teamId, params))
  }
  private selectMute(value: boolean): void {
    if (this.state.busy) { return }
    const mode = value ? V2NIMTeamChatBannedMode.V2NIM_TEAM_CHAT_BANNED_MODE_BANNED_NORMAL : V2NIMTeamChatBannedMode.V2NIM_TEAM_CHAT_BANNED_MODE_UNBAN
    this.rules.choose('chatBannedMode', mode, () => this.state.onMuteTeam(this.teamId, value))
  }
  private groupTextEdit(): boolean {
    return this.kind === 'edit'
  }
  private title(): Resource {
    if (this.kind === 'groups') { return $r('app.string.os_my_groups') }
    if (this.kind === 'members') { return this.mode === 'invite' ? $r('app.string.os_team_add_member_count', this.selected.length.toString()) : $r('app.string.os_members') }
    if (this.kind === 'managers') { return this.mode === 'select' ? $r('app.string.os_select') : $r('app.string.os_manager') }
    if (this.kind === 'permissions') { return $r('app.string.os_group_permissions') }
    if (this.kind === 'transfer') { return $r('app.string.os_transfer_owner') }
    if (this.kind === 'announcement') { return $r('app.string.os_announcement') }
    if (this.kind === 'edit') {
      if (this.field === 'name') { return $r('app.string.os_group_edit_name') }
      if (this.field === 'intro') { return $r('app.string.os_group_edit_description') }
      return $r('app.string.os_my_group_nick')
    }
    return $r('app.string.os_group_info')
  }
  private open(route: string, field: string = '', mode: string = ''): void {
    if (route === RouteNames.CHAT) { openProfileChat(this.pathStack, this.conversationId()); return }
    if (route === RouteNames.MESSAGE_PINS) {
      this.pathStack.pushPathByName(route, new ChatRouteParams(this.conversationId()))
      return
    }
    const params = new ContactRouteParams()
    params.teamId = this.teamId
    if (route === RouteNames.CHAT || route === RouteNames.MESSAGE_SEARCH || route === RouteNames.SHARED_MEDIA || route === RouteNames.SHARED_FILES) {
      params.conversationId = this.conversationId()
    }
    params.field = field
    params.mode = mode
    this.pathStack.pushPathByName(route, params)
  }
  private conversationId(): string {
    return teamConversationId(this.teamId, this.state.team(this.teamId)?.teamType)
  }
  private openTeam(team: V2NIMTeam): void {
    if (team.isValidTeam) {
      openProfileChat(this.pathStack, teamConversationId(team.teamId, team.teamType))
    } else {
      openContactProfile(this.pathStack, RouteNames.GROUP_PROFILE, new ContactRouteParams('', team.teamId))
    }
  }
  private openJoinedTeam(): void {
    const team = this.state.team(this.teamId)
    if (team?.isValidTeam) { this.openTeam(team) }
  }
  private async loadPublicProfile(): Promise<void> {
    const generation = ++this.ownerGeneration
    const id = this.teamId
    const account = this.state.currentAccountId
    await this.state.onLoadTeam(id)
    if (!this.activePage || generation !== this.ownerGeneration || this.teamId !== id || account !== this.state.currentAccountId) { return }
    const ownerId = this.state.team(id)?.ownerAccountId ?? ''
    this.groupOwner = this.state.user(ownerId)
    if (!ownerId || this.groupOwner) { return }
    try {
      const users = await ChatCore.sdk.userService?.getUserListFromCloud([ownerId]) ?? []
      if (this.activePage && generation === this.ownerGeneration && id === this.teamId && account === this.state.currentAccountId) {
        this.groupOwner = users.find(user => user.accountId === ownerId)
      }
    } catch (_) { /* 公开群资料仍可展示；群主资料失败时保留真实owner ID。 */ }
  }
  private async joinPublicTeam(): Promise<void> {
    const teamId = this.teamId
    const applied = await this.state.onJoinTeam(teamId, this.draft)
    if (applied && this.activePage && teamId === this.teamId) { this.openJoinedTeam() }
  }
  private closeGroup(): void {
    if (!this.activePage) { return }
    const names = this.pathStack.getAllPathName()
    if (names.includes(RouteNames.MY_GROUPS)) { this.pathStack.popToName(RouteNames.MY_GROUPS) }
    else { this.pathStack.pop() }
  }
  private async loadGroupInfo(): Promise<void> {
    const generation = ++this.groupInfoGeneration
    const teamId = this.teamId
    this.groupInfoLoading = true
    try {
      await this.state.onLoadTeam(teamId)
      if (!this.activePage || generation !== this.groupInfoGeneration || teamId !== this.teamId) { return }
      const team = this.state.team(teamId)
      if (team?.isValidTeam) {
        this.state.loadSharedContent(teamConversationId(team.teamId, team.teamType))
        this.conversationSettings.attach(team.teamId, team.teamType)
      }
    } finally {
      if (this.activePage && generation === this.groupInfoGeneration && teamId === this.teamId) { this.groupInfoLoading = false }
    }
  }
  private retryConversationSettings(): void {
    if (!this.activePage || this.kind !== 'info' || !this.teamId) { return }
    const team = this.state.team(this.teamId)
    if (team?.isValidTeam) { this.conversationSettings.attach(team.teamId, team.teamType) }
  }
  private toggle(id: string): void {
    this.selected = this.selected.includes(id) ? this.selected.filter(item => item !== id) : this.selected.concat([id])
  }
  private personSearch(accountId: string, member?: V2NIMTeamMember): OsPersonSearchResult {
    return osPersonSearch(accountId, this.query, this.state.user(accountId), this.state.friend(accountId), member,
      accountId === this.state.currentAccountId)
  }
  private friends: ContactDataSource<ContactSectionRow<V2NIMFriend>> = new ContactDataSource<ContactSectionRow<V2NIMFriend>>()
  private members: ContactDataSource<V2NIMTeamMember> = new ContactDataSource<V2NIMTeamMember>()
  private groups: ContactDataSource<V2NIMTeam> = new ContactDataSource<V2NIMTeam>()
  private indexStrategy?: ContactIndexStrategy
  private indexLanguage: string = ''
  private friendRowKey(row: ContactSectionRow<V2NIMFriend>): string {
    return `${row.item.accountId}:${row.section}:${row.startsSection}:` +
      `${this.state.name(row.item.accountId)}:${this.state.avatar(row.item.accountId)}`
  }
  private memberRowKey(member: V2NIMTeamMember): string {
    return `${member.accountId}:${member.memberRole}:` +
      `${this.state.name(member.accountId, this.teamId)}:${this.state.avatar(member.accountId)}`
  }
  private groupRowKey(team: V2NIMTeam): string {
    return `${team.teamId}:${team.name}:${team.avatar ?? ''}:${team.memberCount ?? 0}`
  }
  @Local friendCount: number = 0
  @Local memberCount: number = 0
  @Local groupCount: number = 0
  @Monitor('state.friends', 'state.users', 'state.members', 'state.teams', 'state.currentAccountId', 'query', 'teamId', 'kind', 'ui.language')
  refreshLists(): void {
    if (!this.listsPage()) { return }
    if (!this.indexStrategy || this.indexLanguage !== this.ui.language) {
      this.indexLanguage = this.ui.language
      this.indexStrategy = createContactIndexStrategy(this.ui.language)
    }
    const current = this.state.member(this.teamId, this.state.currentAccountId)
    const owner = current?.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER
    const existingIds = new Set<string>()
    const members = this.state.members.filter(member => {
      if (member.teamId !== this.teamId || !member.inTeam) { return false }
      existingIds.add(member.accountId)
      if (this.kind === 'transfer' && (!owner || member.accountId === this.state.currentAccountId)) { return false }
      if (this.kind === 'managers') {
        if (this.mode === 'select') {
          if (member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER) { return false }
        } else if (member.memberRole !== V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER &&
          member.memberRole !== V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER) { return false }
      }
      return this.personSearch(member.accountId, member).matches
    })
    const selectable = this.state.sortedFriends('').filter(friend => {
      if (existingIds.has(friend.accountId)) { return false }
      return this.personSearch(friend.accountId).matches
    })
    const groups = osJoinedTeams(this.state.teams, undefined, this.query)
      .sort((left, right) => (right.createTime ?? 0) - (left.createTime ?? 0))
    this.friends.replace(
      this.indexStrategy.project(selectable, friend => this.state.name(friend.accountId), friend => friend.accountId).rows,
      row => this.friendRowKey(row))
    this.members.replace(members.sort(compareTeamMembers), member => this.memberRowKey(member))
    this.groups.replace(groups, team => this.groupRowKey(team))
    this.friendCount = selectable.length
    this.memberCount = members.length
    this.groupCount = groups.length
  }
  private listsPage(): boolean {
    return this.kind === 'members' || this.kind === 'managers' || this.kind === 'transfer' || this.kind === 'groups'
  }
  private role(member: V2NIMTeamMember): ResourceStr {
    if (member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER) { return $r('app.string.os_group_owner_role') }
    if (member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER) { return $r('app.string.os_group_admin_role') }
    return ''
  }
  private adminCandidates(): V2NIMTeamMember[] {
    return this.state.members.filter(member => member.teamId === this.teamId && member.inTeam &&
      member.memberRole !== V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER &&
      this.personSearch(member.accountId, member).matches).sort(compareTeamMembers)
  }
  private adminRows(): ContactSectionRow<V2NIMTeamMember>[] {
    if (!this.indexStrategy) { return [] }
    return this.indexStrategy.project(this.adminCandidates(), member => this.state.name(member.accountId, this.teamId),
      member => member.accountId).rows
  }
  private confirm(title: Resource, message: Resource, action: () => void): void {
    this.getUIContext().showAlertDialog({ title: title, message: message,
      primaryButton: { value: $r('app.string.os_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.os_confirm'), fontColor: $r('app.color.os_danger'), action: action } })
  }
  private activePage: boolean = false
  private avatarPickerOpen: boolean = false
  private async save(): Promise<void> {
    if (this.kind === 'managers' && this.mode === 'select') {
      if (!this.state.owner(this.teamId) || this.state.busy || this.selected.length === 0) { return }
      const teamId = this.teamId
      const ids = this.selected.slice()
      for (const id of ids) {
        if (!this.activePage || teamId !== this.teamId) { return }
        const saved = await this.state.onSetManager(teamId, id, true)
        if (!saved) { return }
        if (this.activePage && teamId === this.teamId) { this.selected = this.selected.filter(item => item !== id) }
      }
      if (this.activePage && teamId === this.teamId) { this.pathStack.pop() }
      return
    }
    if (this.kind === 'members' && this.mode === 'invite') {
      if (this.state.invites(this.teamId)) {
        const attempted = this.selected.slice()
        const teamId = this.teamId
        const invited = await this.state.onInviteMembers(teamId, attempted)
        if (!this.activePage || teamId !== this.teamId) { return }
        if (invited) { this.pathStack.pop() }
        else {
          const failed = attempted.filter(id => this.state.failedInviteeAccountIds.includes(id))
          this.selected = failed.length > 0 ? failed : attempted
        }
      }
      return
    }
    if (this.field === 'teamNick') {
      const saved = await this.state.onSaveTeamNick(this.teamId, this.draft.trim())
      if (saved && this.activePage) { this.pathStack.pop() }
      return
    }
    if (!this.state.edits(this.teamId)) { return }
    const params: V2NIMUpdateTeamInfoParams = {}
    if (this.kind === 'announcement') { params.announcement = this.draft }
    if (this.field === 'name') { params.name = this.draft.trim() }
    if (this.field === 'intro') { params.intro = this.draft }
    const saved = await this.state.onUpdateTeam(this.teamId, params)
    if (saved && this.activePage) { this.pathStack.pop() }
  }
  private canSave(): boolean {
    if (this.state.busy) { return false }
    if (this.kind === 'managers' && this.mode === 'select') { return this.state.owner(this.teamId) && this.selected.length > 0 }
    if (this.kind === 'members') { return this.state.invites(this.teamId) && this.selected.length > 0 }
    if (this.field === 'teamNick') { return this.draft.trim().length > 0 && this.state.member(this.teamId, this.state.currentAccountId) !== undefined }
    return this.state.edits(this.teamId) && (this.field !== 'name' || this.draft.trim().length > 0)
  }
  @Builder private teamRow(team: V2NIMTeam) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        OsTeamAvatar({ teamId: team.teamId, name: team.name, avatar: team.avatar, avatarSize: 40 })
        Column({ space: 4 }) {
          Text(team.name).fontSize(14).fontColor($r('app.color.os_text_primary')).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').direction(this.ui.direction).textAlign(TextAlign.Start)
          Text(osMemberCount(getContext(this).resourceManager, team.memberCount ?? 0, this.ui.language)).fontSize(12)
            .fontColor($r('app.color.os_text_secondary')).width('100%').direction(this.ui.direction).textAlign(TextAlign.Start)
        }.layoutWeight(1).direction(this.ui.direction)
        OsIcon({ source: $r('app.media.os_chevron_end'),
          iconSize: 16, tint: $r('app.color.os_text_tertiary') })
      }.direction(this.ui.direction).width('100%').height(64)
    }.width('100%').padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) }).borderRadius(0)
      .backgroundColor(Color.Transparent).border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
      .onClick(() => this.openTeam(team))
  }
  @Builder private letterHeader(value: string) {
    Text(value).fontSize(12).fontColor($r('app.color.os_text_tertiary')).width('100%')
      .direction(this.ui.direction).textAlign(TextAlign.Start).height(30)
      .width('calc(100% - 40vp)').margin({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
  }
  @Builder private selectedStrip() {
    if (this.selected.length > 0) {
      Row({ space: 8 }) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.selected, (id: string) => {
              OsAvatar({ accountId: id, name: this.state.avatarName(id), avatar: this.state.avatar(id), avatarSize: 44 })
            }, (id: string) => id)
          }.direction(this.ui.direction)
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
          .align(this.ui.direction === Direction.Rtl ? Alignment.End : Alignment.Start)
        OsIcon({ source: $r('app.media.os_chevron_end'),
          iconSize: 16, tint: $r('app.color.os_text_tertiary') })
      }.direction(this.ui.direction).width('100%').padding({ top: 6, bottom: 12 })
        .onClick(() => {
          this.getUIContext().getFocusController().clearFocus()
          this.selectedMode = true
        })
        .accessibilityText($r('app.string.os_team_selected', this.selected.length.toString()))
    }
  }
  @Builder private searchField() {
    Column({ space: 12 }) {
      OsSearchField({ value: this.query, placeholder: $r('app.string.os_search'), placeholderTint: $r('app.color.os_text_tertiary'), onChange: value => this.query = value })
      if (this.kind === 'members' && this.mode === 'invite') { this.selectedStrip() }
    }.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(16) })
  }
  @Builder private friendChoice(friend: V2NIMFriend) {
    TeamChoiceRow({ accountId: friend.accountId, query: this.query, selected: this.selected.includes(friend.accountId), onPress: () => this.toggle(friend.accountId) })
  }
  @Builder private memberRow(member: V2NIMTeamMember) {
    Column() {
      Row({ space: 8 }) {
        Row({ space: 12 }) {
          OsAvatar({ accountId: member.accountId, name: this.state.avatarName(member.accountId),
            avatar: this.state.avatar(member.accountId), avatarSize: 40 })
          Column({ space: 3 }) {
            OsSearchName({ name: this.state.name(member.accountId, this.teamId), query: this.query,
              secondaryText: this.personSearch(member.accountId, member).secondaryText })
          }.direction(this.ui.direction).layoutWeight(1).alignItems(HorizontalAlign.Start)
          if (this.role(member) !== '') {
            Text(this.role(member)).fontSize(13).lineHeight(20)
              .fontColor(member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER ? $r('app.color.os_link') : $r('app.color.os_text_primary'))
              .padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8), top: LengthMetrics.vp(2), bottom: LengthMetrics.vp(2) })
              .border({ width: 1, color: $r('app.color.os_border'), radius: 14 }).borderRadius(14)
              .direction(this.ui.direction).maxLines(1)
          }
        }.id(`team-member-${member.accountId}`).direction(this.ui.direction).layoutWeight(1).constraintSize({ minHeight: 68 })
          .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(8), bottom: LengthMetrics.vp(8) })
          .accessibilityText(this.state.name(member.accountId, this.teamId)).onClick(() => {
            if (this.kind === 'transfer') {
              if (this.state.owner(this.teamId)) {
                this.confirm($r('app.string.os_transfer_owner'), $r('app.string.os_transfer_owner_confirm'), async () => { if (await this.state.onTransferTeam(this.teamId, member.accountId)) { if (this.activePage) { this.pathStack.pop() } } })
              }
            } else {
              openContactProfile(this.pathStack, RouteNames.CONTACT_INFO, new ContactRouteParams(member.accountId))
            }
          })
        if (this.kind === 'managers' && this.state.owner(this.teamId)) {
          ContactActionPill({ title: member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER ? $r('app.string.os_remove_manager') : $r('app.string.os_set_manager'),
            buttonEnabled: !this.state.busy,
            onPress: () => this.state.onSetManager?.(this.teamId, member.accountId, member.memberRole !== V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER) })
        }
      }.direction(this.ui.direction).width('100%')
    }.width('100%')
  }
  @Builder private administratorRow(member: V2NIMTeamMember) {
    Row({ space: 8 }) {
      Row({ space: 12 }) {
        OsAvatar({ accountId: member.accountId, name: this.state.avatarName(member.accountId),
          avatar: this.state.avatar(member.accountId), avatarSize: 40 })
        Column({ space: 3 }) {
          OsSearchName({ name: this.state.name(member.accountId, this.teamId), query: this.query,
            secondaryText: this.personSearch(member.accountId, member).secondaryText })
        }.layoutWeight(1).direction(this.ui.direction).alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).direction(this.ui.direction).height(68)
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(12) })
        .onClick(() => openContactProfile(this.pathStack, RouteNames.CONTACT_INFO, new ContactRouteParams(member.accountId)))
      if (member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER) {
        Text($r('app.string.os_group_owner_role')).fontSize(13).lineHeight(20).fontColor($r('app.color.os_link'))
          .padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8), top: LengthMetrics.vp(2), bottom: LengthMetrics.vp(2) })
          .border({ width: 1, color: $r('app.color.os_border'), radius: 14 }).borderRadius(14)
          .direction(this.ui.direction).maxLines(1).margin({ end: LengthMetrics.vp(14) })
      } else if (this.state.owner(this.teamId)) {
        Button($r('app.string.os_remove')).fontSize(14).fontWeight(FontWeight.Regular).fontColor($r('app.color.os_text_primary'))
          .height(40).padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8) })
          .margin({ end: LengthMetrics.vp(14) })
          .backgroundColor(Color.Transparent).enabled(!this.state.busy)
          .onClick(() => this.openRemoveAdmin(member))
      }
    }.width('100%').height(68).direction(this.ui.direction)
  }
  @Builder private addAdministratorRow() {
    Row({ space: 12 }) {
      Stack() { OsIcon({ source: $r('app.media.os_plus'), iconSize: 20, tint: $r('app.color.os_text_primary') }) }
        .width(40).height(40).borderRadius(20).backgroundColor($r('app.color.os_surface'))
      Text($r('app.string.os_add_administrator')).fontSize(16).fontColor($r('app.color.os_text_primary'))
        .direction(this.ui.direction).textAlign(TextAlign.Start).layoutWeight(1)
    }.width('100%').height(68).padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      .direction(this.ui.direction)
      .onClick(() => { this.selected = []; this.open(RouteNames.GROUP_MANAGERS, '', 'select') })
  }
  @Builder private pageList() {
    if (this.kind === 'groups') {
      List() {
        LazyForEach(this.groups, (team: V2NIMTeam) => { ListItem() { this.teamRow(team) } },
          (team: V2NIMTeam) => this.groupRowKey(team))
        if (this.groupCount === 0 || this.state.failed) {
          ListItem() { ContactListEmpty({ title: $r('app.string.os_no_groups'), loading: this.state.loading,
            failed: this.state.failed, onRetry: () => this.state.onLoadTeams() }) }.height(180)
        }
      }.width('100%').layoutWeight(1).cachedCount(5).scrollBar(BarState.Off).padding({ bottom: 24 })
    } else if (this.selectedMode) {
      List() {
        ForEach(this.selected, (id: string) => {
          ListItem() { TeamChoiceRow({ accountId: id, remove: true, onPress: () => this.toggle(id) }) }
        }, (id: string) => id)
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
    } else if (this.kind === 'members' && this.mode === 'invite') {
      if (this.kind === 'members' && this.state.invites(this.teamId)) { this.searchField() }
      List() {
        if (this.state.invites(this.teamId)) {
          LazyForEach(this.friends, (row: ContactSectionRow<V2NIMFriend>) => {
            ListItem() {
              Column() {
                if (row.startsSection) {
                  this.letterHeader(row.section)
                }
                this.friendChoice(row.item)
              }
            }
          }, (row: ContactSectionRow<V2NIMFriend>) => this.friendRowKey(row))
          if (this.friendCount === 0 || this.state.failed) {
            ListItem() { ContactListEmpty({ title: $r('app.string.os_empty_contacts'), loading: this.state.loading,
              failed: this.state.failed, onRetry: () => this.state.onLoadContacts() }) }.height(180)
          }
        }
      }.width('100%').layoutWeight(1).cachedCount(5).scrollBar(BarState.Off).padding({ bottom: 24 })
    } else if (this.kind === 'managers' && this.mode === 'select') {
      this.searchField()
      List() {
        ForEach(this.adminRows(), (row: ContactSectionRow<V2NIMTeamMember>) => {
          ListItem() {
            Column() {
              if (row.startsSection) { this.letterHeader(row.section) }
              TeamChoiceRow({ accountId: row.item.accountId, query: this.query,
                selected: row.item.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER ||
                  this.selected.includes(row.item.accountId),
                locked: row.item.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER,
                onPress: () => this.toggle(row.item.accountId) })
            }
          }
        }, (row: ContactSectionRow<V2NIMTeamMember>) => row.item.accountId)
        if (this.adminRows().length === 0 || this.state.failed) {
          ListItem() { ContactListEmpty({ title: $r('app.string.os_no_members'), loading: this.state.loading,
            failed: this.state.failed, onRetry: () => this.state.onLoadMembers(this.teamId) }) }.height(180)
        }
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off).padding({ bottom: 24 })
    } else if (this.kind === 'managers') {
      this.searchField()
      List() {
        LazyForEach(this.members, (member: V2NIMTeamMember) => {
          ListItem() { this.administratorRow(member) }
        }, (member: V2NIMTeamMember) => this.memberRowKey(member))
        if (this.memberCount === 0 || this.state.failed) {
          ListItem() { ContactListEmpty({ title: $r('app.string.os_no_members'), loading: this.state.loading,
            failed: this.state.failed, onRetry: () => this.state.onLoadMembers(this.teamId) }) }.height(180)
        }
        if (this.state.owner(this.teamId)) { ListItem() { this.addAdministratorRow() } }
      }.width('100%').layoutWeight(1).cachedCount(5).scrollBar(BarState.Off).padding({ bottom: 24 })
    } else {
      this.searchField()
      List() {
        LazyForEach(this.members, (member: V2NIMTeamMember) => {
          if (this.kind === 'members') {
            TeamMemberRow({ teamId: this.teamId, member: member, query: this.query,
              removable: this.state.managesMember(this.teamId, member.accountId),
              onPress: () => openContactProfile(this.pathStack, RouteNames.CONTACT_INFO, new ContactRouteParams(member.accountId)),
              onRemove: () => this.openRemoveMember(member) })
          } else {
            ListItem() { this.memberRow(member) }
          }
        }, (member: V2NIMTeamMember) => this.memberRowKey(member))
        if (this.memberCount === 0 || this.state.failed) {
          ListItem() { ContactListEmpty({ title: $r('app.string.os_no_members'), loading: this.state.loading,
            failed: this.state.failed, onRetry: () => this.state.onLoadMembers(this.teamId) }) }.height(180)
        }
      }.width('100%').layoutWeight(1).cachedCount(5).scrollBar(BarState.Off).padding({ bottom: 24 })
    }
  }
  @Builder private groupInfo() {
    Column({ space: 12 }) {
      Column({ space: 24 }) {
        TeamProfileIdentity({ teamId: this.teamId, name: this.state.team(this.teamId)?.name ?? '',
          avatar: this.avatarPreview || this.state.team(this.teamId)?.avatar || '',
          avatarEditable: this.state.manages(this.teamId), onAvatar: () => {
            if (this.state.manages(this.teamId)) { this.showAvatarSheet = true }
          } })
        if (!this.isDiscussion()) { TeamIntro({ value: this.state.team(this.teamId)?.intro ?? '' }) }
      }.width('100%').padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8), bottom: LengthMetrics.vp(16) })
      TeamMemberStrip({ teamId: this.teamId, onMembers: () => this.open(RouteNames.GROUP_MEMBERS),
        onInvite: () => this.open(RouteNames.GROUP_MEMBERS, '', 'invite'),
        onMember: id => openContactProfile(this.pathStack, RouteNames.CONTACT_INFO, new ContactRouteParams(id)) })
        .padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(16) })
        .backgroundColor($r('app.color.os_background')).borderRadius(20)
      Column({ space: 0 }) {
        TeamSection({ title: $r('app.string.os_team_settings') })
        TeamSetting({ title: $r('app.string.os_team_mark'), onPress: () => this.open(RouteNames.MESSAGE_PINS) })
        TeamSetting({ title: $r('app.string.os_team_history'), onPress: () => this.open(RouteNames.MESSAGE_SEARCH) })
      }.width('100%').padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(18), bottom: LengthMetrics.vp(8) })
        .backgroundColor($r('app.color.os_background')).borderRadius(20)
      if (!this.isDiscussion() && this.state.member(this.teamId, this.state.currentAccountId)) {
        Column() {
          TeamSection({ title: $r('app.string.os_team_my_settings') })
          TeamSetting({ title: $r('app.string.os_my_group_nick'),
            detail: this.state.member(this.teamId, this.state.currentAccountId)?.teamNick ?? '',
            onPress: () => this.open(RouteNames.GROUP_EDIT, 'teamNick') })
          if (this.state.owner(this.teamId)) {
            TeamRuleSwitch({ title: $r('app.string.os_mute_group'), teamId: this.teamId,
              field: 'chatBannedMode', rules: this.rules, onToggle: value => this.selectMute(value) })
          }
        }.width('100%').padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(18), bottom: LengthMetrics.vp(8) })
          .backgroundColor($r('app.color.os_background')).borderRadius(20)
      }
      if (!this.isDiscussion() && this.state.manages(this.teamId)) {
        Column() {
          TeamSection({ title: $r('app.string.os_team_permission') })
          if (this.state.owner(this.teamId)) {
            TeamSetting({ title: $r('app.string.os_manager'), onPress: () => this.open(RouteNames.GROUP_MANAGERS) })
          }
          TeamSetting({ title: $r('app.string.os_invite_permission'),
            detail: this.rules.value('inviteMode', this.state.team(this.teamId)?.inviteMode ?? V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_MANAGER) === V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL ?
              $r('app.string.os_all_members') : $r('app.string.os_admins_only'), onPress: () => { this.permissionSheetField = 'invite' } })
          TeamSetting({ title: $r('app.string.os_edit_permission'),
            detail: this.rules.value('updateInfoMode', this.state.team(this.teamId)?.updateInfoMode ?? V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER) === V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL ?
              $r('app.string.os_all_members') : $r('app.string.os_admins_only'), onPress: () => { this.permissionSheetField = 'edit' } })
          TeamRuleSwitch({ title: $r('app.string.os_invitation_approval'), teamId: this.teamId, field: 'agreeMode', rules: this.rules,
            onToggle: value => this.selectRule('agreeMode', value ? V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_AUTH : V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_NO_AUTH,
              { agreeMode: value ? V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_AUTH : V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_NO_AUTH }) })
          TeamRuleSwitch({ title: $r('app.string.os_join_needs_approval'), teamId: this.teamId, field: 'joinMode', rules: this.rules,
            onToggle: value => this.selectRule('joinMode', value ? V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_APPLY : V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE,
              { joinMode: value ? V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_APPLY : V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE }) })
        }.width('100%').padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(18), bottom: LengthMetrics.vp(8) })
          .backgroundColor($r('app.color.os_background')).borderRadius(20)
      }
      Column() {
        if (this.isDiscussion() && this.state.canLeaveTeam(this.teamId)) {
          TeamSetting({ title: $r('app.string.os_leave_discussion'), destructive: true, blocked: this.state.busy,
            onPress: () => this.confirm($r('app.string.os_leave_discussion'), $r('app.string.os_leave_discussion_confirm'), async () => { if (await this.state.onLeaveTeam(this.teamId)) { this.closeGroup() } }) })
        } else if (this.state.owner(this.teamId)) {
          TeamSetting({ title: $r('app.string.os_dismiss_group'), destructive: true,
            blocked: this.state.busy,
            onPress: () => this.confirm($r('app.string.os_dismiss_group'), $r('app.string.os_dismiss_group_confirm'), async () => { if (await this.state.onDismissTeam(this.teamId)) { this.closeGroup() } }) })
        } else if (this.state.canLeaveTeam(this.teamId)) {
          TeamSetting({ title: $r('app.string.os_leave_group'), destructive: true,
            blocked: this.state.busy,
            onPress: () => this.confirm($r('app.string.os_leave_group'), $r('app.string.os_leave_group_confirm'), async () => { if (await this.state.onLeaveTeam(this.teamId)) { this.closeGroup() } }) })
        }
      }.width('100%').padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
        .backgroundColor($r('app.color.os_background')).borderRadius(20)
    }.width('100%').padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), bottom: LengthMetrics.vp(32) })
  }
  @Builder private menuHeader(title: ResourceStr, centered: boolean) {
    Stack() {
      if (centered) {
        Text(title).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
          .direction(this.ui.direction).textAlign(TextAlign.Center).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%').padding({ start: LengthMetrics.vp(92), end: LengthMetrics.vp(92) }).hitTestBehavior(HitTestMode.None)
      }
      Row({ space: 8 }) {
        OsGlassButton({ source: $r('app.media.os_chat_back'),
          label: $r('app.string.os_back'), onPress: () => this.back() })
        if (centered) { Blank().layoutWeight(1) }
        else {
          if (this.kind === 'info' && this.compactGroupHeader) {
            Row({ space: 8 }) {
              OsTeamAvatar({ teamId: this.teamId, name: this.state.team(this.teamId)?.name ?? '', avatar: this.avatarPreview || this.state.team(this.teamId)?.avatar || '', avatarSize: 32 })
              Column({ space: 2 }) {
                Text(this.state.team(this.teamId)?.name ?? '').fontSize(14).fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.os_text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').textAlign(TextAlign.Start)
                Text(osMemberCount(getContext(this).resourceManager, this.state.team(this.teamId)?.memberCount ?? 0, this.ui.language))
                  .fontSize(12).fontColor($r('app.color.os_text_secondary')).width('100%').textAlign(TextAlign.Start)
              }.layoutWeight(1).direction(this.ui.direction)
            }.id('group-compact-identity').layoutWeight(1).direction(this.ui.direction).transition(TransitionEffect.OPACITY)
          } else if (this.kind === 'info') { Blank().layoutWeight(1) }
          else {
            Text(title).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
              .direction(this.ui.direction).textAlign(TextAlign.Start).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          }
        }
        if (this.kind === 'members') {
          if (this.state.invites(this.teamId)) {
            OsGlassButton({ source: $r('app.media.os_contacts_add_header'), label: $r('app.string.os_add_members'),
              onPress: () => this.open(RouteNames.GROUP_MEMBERS, '', 'invite') })
          }
        } else if (this.kind === 'info' ? this.state.edits(this.teamId) : (this.state.invites(this.teamId) || this.state.manages(this.teamId))) {
          OsGlassButton({ source: $r('app.media.os_chat_more'), label: $r('app.string.os_more'),
            onPress: () => this.showMenu = !this.showMenu })
            .bindMenu(this.showMenu, this.infoMenu, {
              placement: this.ui.direction === Direction.Rtl ? Placement.BottomLeft : Placement.BottomRight,
              offset: { x: 0, y: 2 }, layoutRegionMargin: { left: 20, right: 20 },
              backgroundColor: $r('app.color.os_background'), borderRadius: 20,
              onDisappear: () => this.showMenu = false
            })
        }
      }.direction(this.ui.direction).height(60).width('100%')
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
    }.height(60).width('100%')
  }
  @Builder private menuAction(title: Resource, icon: Resource, action: () => void) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        OsIcon({ source: icon, iconSize: 20, tint: $r('app.color.os_text_primary') })
        Text(title).fontSize(16).fontColor($r('app.color.os_text_primary')).maxLines(2).layoutWeight(1)
          .direction(this.ui.direction).textAlign(TextAlign.Start)
      }.width('100%').direction(this.ui.direction)
    }.width('100%').constraintSize({ minHeight: 50 }).padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
      .backgroundColor(Color.Transparent).borderRadius(0).onClick(() => { this.showMenu = false; action() })
  }
  @Builder private infoMenu() {
    Column() {
      if (this.kind === 'info') {
        this.menuAction($r('app.string.os_group_edit_name'), $r('app.media.os_group'), () => this.open(RouteNames.GROUP_EDIT, 'name'))
        if (!this.isDiscussion()) { this.menuAction($r('app.string.os_group_edit_description'), $r('app.media.os_info'), () => this.open(RouteNames.GROUP_EDIT, 'intro')) }
      } else {
        if (this.state.invites(this.teamId)) {
          this.menuAction($r('app.string.os_add_members'), $r('app.media.os_plus'), () => this.open(RouteNames.GROUP_MEMBERS, '', 'invite'))
        }
        if (!this.isDiscussion() && this.state.manages(this.teamId)) {
          this.menuAction($r('app.string.os_managers'), $r('app.media.os_group'), () => this.open(RouteNames.GROUP_MANAGERS))
        }
        if (!this.isDiscussion() && this.state.owner(this.teamId)) {
          this.menuAction($r('app.string.os_transfer_owner'), $r('app.media.os_group'), () => this.open(RouteNames.GROUP_TRANSFER))
        }
      }
    // 原生菜单外壳每边4vp；两行内容192×114，外壳最终200×122，与最新菜单稿一致。
    }.direction(this.ui.direction).width(192).padding({ top: 7, bottom: 7 })
      .backgroundColor($r('app.color.os_background')).borderRadius(16)
  }
  @Builder private permissions() {
    if (this.state.manages(this.teamId)) {
      Column({ space: 24 }) {
        if (!this.field || this.field === 'join') { Column() {
          ContactSectionTitle({ title: $r('app.string.os_join_permission') })
          TeamRuleChoice({ title: $r('app.string.os_join_freely'), teamId: this.teamId, field: 'joinMode', target: V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE, rules: this.rules,
            onSelect: () => this.selectRule('joinMode', V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE, { joinMode: V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE }) })
          TeamRuleChoice({ title: $r('app.string.os_join_approval'), teamId: this.teamId, field: 'joinMode', target: V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_APPLY, rules: this.rules,
            onSelect: () => this.selectRule('joinMode', V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_APPLY, { joinMode: V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_APPLY }) })
          TeamRuleChoice({ title: $r('app.string.os_invite_only'), teamId: this.teamId, field: 'joinMode', target: V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_INVITE, rules: this.rules,
            onSelect: () => this.selectRule('joinMode', V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_INVITE, { joinMode: V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_INVITE }) })
        }.width('100%')
        }
        if (!this.field || this.field === 'invite') { Column() {
          ContactSectionTitle({ title: $r('app.string.os_invite_permission') })
          TeamRuleChoice({ title: $r('app.string.os_admins_only'), teamId: this.teamId, field: 'inviteMode', target: V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_MANAGER, rules: this.rules,
            onSelect: () => this.selectRule('inviteMode', V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_MANAGER, { inviteMode: V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_MANAGER }) })
          TeamRuleChoice({ title: $r('app.string.os_all_members'), teamId: this.teamId, field: 'inviteMode', target: V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL, rules: this.rules,
            onSelect: () => this.selectRule('inviteMode', V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL, { inviteMode: V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL }) })
        }.width('100%')
        }
        if (!this.field || this.field === 'edit') { Column() {
          ContactSectionTitle({ title: $r('app.string.os_edit_permission') })
          TeamRuleChoice({ title: $r('app.string.os_admins_only'), teamId: this.teamId, field: 'updateInfoMode', target: V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER, rules: this.rules,
            onSelect: () => this.selectRule('updateInfoMode', V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER, { updateInfoMode: V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER }) })
          TeamRuleChoice({ title: $r('app.string.os_all_members'), teamId: this.teamId, field: 'updateInfoMode', target: V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL, rules: this.rules,
            onSelect: () => this.selectRule('updateInfoMode', V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL, { updateInfoMode: V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL }) })
        }.width('100%')
        }
        if (!this.field) { Column() {
          ContactSectionTitle({ title: $r('app.string.os_invitation_approval') })
          TeamRuleChoice({ title: $r('app.string.os_approval_required'), teamId: this.teamId, field: 'agreeMode', target: V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_AUTH, rules: this.rules,
            onSelect: () => this.selectRule('agreeMode', V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_AUTH, { agreeMode: V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_AUTH }) })
          TeamRuleChoice({ title: $r('app.string.os_approval_not_required'), teamId: this.teamId, field: 'agreeMode', target: V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_NO_AUTH, rules: this.rules,
            onSelect: () => this.selectRule('agreeMode', V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_NO_AUTH, { agreeMode: V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_NO_AUTH }) })
        }.width('100%')
        }
      }.width('100%').padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16), top: LengthMetrics.vp(24), bottom: LengthMetrics.vp(32) })
    }
  }
  @Builder private publicProfile() {
    Column({ space: 20 }) {
      ContactIdentity({ accountId: this.teamId, name: this.state.team(this.teamId)?.name ?? this.teamId,
        avatar: this.state.team(this.teamId)?.avatar ?? '', teamAvatar: true,
        detail: $r('app.string.os_search_result_group_id', this.teamId) })
      Text(this.state.team(this.teamId)?.intro ?? '').fontSize(16).lineHeight(24).fontColor($r('app.color.os_profile_sign'))
        .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      if (this.state.team(this.teamId)?.ownerAccountId) {
        Row({ space: 12 }) {
          OsAvatar({ accountId: this.state.team(this.teamId)?.ownerAccountId ?? '',
            name: this.groupOwner?.name || this.state.team(this.teamId)?.ownerAccountId || '', avatar: this.groupOwner?.avatar ?? '', avatarSize: 40 })
          Text(this.groupOwner?.name || this.state.team(this.teamId)?.ownerAccountId || '').fontSize(16)
            .fontColor($r('app.color.os_text_primary')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Start).layoutWeight(1)
          Text($r('app.string.os_group_owner')).fontSize(12).fontColor($r('app.color.os_link'))
            .padding({ start: LengthMetrics.vp(10), end: LengthMetrics.vp(10), top: LengthMetrics.vp(4), bottom: LengthMetrics.vp(4) })
            .border({ width: 1, color: $r('app.color.os_border') }).borderRadius(16)
        }.direction(this.ui.direction).width('calc(100% - 24vp)').constraintSize({ minHeight: 64 })
          .padding(12).borderRadius(20).backgroundColor($r('app.color.os_background'))
      }
    }.width('100%').padding({ bottom: 24 })
  }
  @Builder private clearDraftButton() {
    Button({ type: ButtonType.Circle }) {
      Stack() {
        OsIcon({ source: $r('app.media.os_close'), iconSize: 10, tint: $r('app.color.os_on_avatar') })
      }.width(14).height(14).borderRadius(7).backgroundColor($r('app.color.os_text_tertiary'))
    }.width(24).height(32).backgroundColor(Color.Transparent).focusOnTouch(false)
      .enabled(this.draft.length > 0).opacity(this.draft.length > 0 ? 1 : 0.35)
      .accessibilityText($r('app.string.os_clear_input'))
      .onClick(() => { this.draft = '' })
  }
  @Builder private draftCounter(limit: number) {
    Text(`${this.draft.length}/${limit}`).fontSize(12).fontColor($r('app.color.os_text_tertiary'))
      .direction(Direction.Ltr).maxLines(1)
  }
  @Builder private groupTextField() {
    Column() {
      if (this.field === 'intro') {
        Column({ space: 4 }) {
          TextArea({ text: this.draft, placeholder: $r('app.string.os_group_intro') })
            .width('100%').height(100).fontSize(16).lineHeight(24).fontColor($r('app.color.os_text_primary'))
            .backgroundColor(Color.Transparent).borderRadius(20)
            .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(4) })
            .maxLength(100).defaultFocus(true).onChange((value: string) => this.draft = value)
          Row({ space: 8 }) {
            Blank()
            this.clearDraftButton()
            this.draftCounter(100)
          }.width('100%').height(32).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
            .direction(this.ui.direction)
        }.width('100%').backgroundColor($r('app.color.os_surface')).borderRadius(20)
      } else {
        Row({ space: 8 }) {
          TextInput({ text: this.draft, placeholder: this.field === 'name' ? $r('app.string.os_group_name') : $r('app.string.os_my_group_nick') })
            .layoutWeight(1).height(40).fontSize(16).fontColor($r('app.color.os_text_primary'))
            .backgroundColor(Color.Transparent).padding(0).direction(this.ui.direction)
            .maxLength(30).defaultFocus(true).onChange((value: string) => this.draft = value)
          this.clearDraftButton()
          this.draftCounter(30)
        }.width('100%').height(40).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
          .backgroundColor($r('app.color.os_surface')).borderRadius(20).direction(this.ui.direction)
      }
    }.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(12) })
  }
  @Builder private formContent() {
    if (this.groupTextEdit()) { this.groupTextField() }
    else if (this.kind === 'announcement' && !this.state.edits(this.teamId)) {
      Column({ space: 16 }) {
        ContactSectionTitle({ title: $r('app.string.os_announcement') })
        Text(this.state.team(this.teamId)?.announcement || $r('app.string.os_no_announcement')).fontSize(14)
          .fontColor($r('app.color.os_text_secondary')).direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
      }.width('100%').padding(16)
    } else {
      ContactField({ title: this.title(), value: this.draft, multiline: this.field === 'intro' || this.kind === 'announcement',
        maxLength: this.kind === 'announcement' ? 5000 : this.field === 'intro' ? 255 : 64, onChange: value => this.draft = value })
    }
  }
  private updateProfileScroll(): void {
    if (!this.activePage || this.kind !== 'info') { return }
    const compact = this.profileScroller.currentOffset().yOffset > 128
    if (compact !== this.compactGroupHeader) {
      this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseInOut }, () => this.compactGroupHeader = compact)
    }
  }
  private async pickGroupAvatar(capture: boolean): Promise<void> {
    if (this.avatarBusy || this.avatarPickerOpen || !this.activePage) { return }
    const teamId = this.teamId
    if (!teamId || !this.state.manages(teamId)) { return }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined
    if (!context) { return }
    const accountId = this.state.currentAccountId
    const current = (): boolean => this.activePage && this.teamId === teamId &&
      this.state.currentAccountId === accountId && this.state.manages(teamId)
    this.avatarBusy = true
    this.avatarPickerOpen = true
    try {
      let uri = ''
      if (capture) {
        const result = await cameraPicker.pick(context, [cameraPicker.PickerMediaType.PHOTO],
          { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK })
        if (result.resultCode === 0 && result.resultUri) { uri = result.resultUri }
      } else {
        uri = await pickTeamAvatarPhoto()
      }
      if (!uri || !current()) { return }
      const url = await uploadTeamAvatarUri(uri, context.cacheDir, accountId, current)
      if (!url || !current()) { return }
      await this.state.onUpdateTeam(teamId, { avatar: url })
    } catch (_) {
      if (current()) { this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_load_failed') }) }
    } finally {
      this.avatarPickerOpen = false
      this.avatarBusy = false
    }
  }
  private openRemoveMember(member: V2NIMTeamMember): void {
    if (this.kind !== 'members' || !this.state.managesMember(this.teamId, member.accountId)) { return }
    this.removeTeamId = this.teamId
    this.removeAccountId = member.accountId
    this.removeName = this.state.name(member.accountId, this.teamId)
    this.removeKind = 'member'
    this.removeSheetOpen = true
  }
  private openRemoveAdmin(member: V2NIMTeamMember): void {
    if (this.kind !== 'managers' || !this.state.owner(this.teamId) ||
      member.memberRole !== V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER) { return }
    this.removeTeamId = this.teamId
    this.removeAccountId = member.accountId
    this.removeName = this.state.name(member.accountId, this.teamId)
    this.removeKind = 'admin'
    this.removeSheetOpen = true
  }
  private closeRemoveMember(): void {
    this.removeSheetOpen = false
    this.removeTeamId = ''
    this.removeAccountId = ''
    this.removeName = ''
    this.removeKind = 'member'
  }
  private async confirmRemoveMember(): Promise<void> {
    if (this.state.busy || !this.removeSheetOpen) { return }
    const teamId = this.removeTeamId
    const accountId = this.removeAccountId
    if (!teamId || !accountId || !this.state.managesMember(teamId, accountId)) { this.closeRemoveMember(); return }
    const saved = await this.state.onRemoveMember(teamId, accountId)
    if (saved && this.activePage && this.teamId === teamId) { this.closeRemoveMember() }
  }
  private async confirmRemoveAdmin(): Promise<void> {
    if (this.state.busy || !this.removeSheetOpen) { return }
    const teamId = this.removeTeamId
    const accountId = this.removeAccountId
    if (!teamId || !accountId || !this.state.owner(teamId)) { this.closeRemoveMember(); return }
    const saved = await this.state.onSetManager(teamId, accountId, false)
    if (saved && this.activePage && this.teamId === teamId) { this.closeRemoveMember() }
  }
  private confirmRemoveAction(): void {
    if (this.removeKind === 'admin') { this.confirmRemoveAdmin().catch(() => {}) }
    else { this.confirmRemoveMember().catch(() => {}) }
  }
  private hidePage(): void {
    // 系统相册/相机临时覆盖不代表离开本页；保留编辑器接收返回值。
    if (this.avatarPickerOpen) { return }
    this.ownerGeneration++
    this.activePage = false
    this.groupInfoGeneration++
    OsWindowSurface.shared.hide(this.surfaceId)
    this.conversationSettings.detach()
    this.rules.detach()
    this.showAvatar = false
    this.avatarEditing = false
    this.showAvatarSheet = false
    this.permissionSheetField = ''
    this.avatarPreview = ''
    this.avatarPreviewUrl = ''
    this.showMenu = false
    this.removeSheetOpen = false
    this.removeTeamId = ''
    this.removeAccountId = ''
    this.removeName = ''
    this.removeKind = 'member'
  }

  aboutToDisappear(): void { this.avatarPickerOpen = false; this.hidePage() }
  @Monitor('showAvatar', 'avatarEditing')
  updateWindowSurface(): void {
    if (this.activePage && (this.kind === 'info' || this.kind === 'profile')) {
      OsWindowSurface.shared.show(this.surfaceId, this.showAvatar ? (this.avatarEditing ? OsWindowSurfaceKind.MediaEditor : OsWindowSurfaceKind.Media) : OsWindowSurfaceKind.Profile, $r('app.color.os_surface'), true, 0)
    }
  }
  private back(): void {
    if (this.removeSheetOpen) {
      this.removeSheetOpen = false
      this.removeTeamId = ''
      this.removeAccountId = ''
      this.removeName = ''
      this.removeKind = 'member'
    }
    else if (this.permissionSheetField) { this.permissionSheetField = '' }
    else if (this.showAvatarSheet) { this.showAvatarSheet = false }
    else if (this.showAvatar) { this.showAvatar = false; this.avatarEditing = false; this.avatarPreview = ''; this.avatarPreviewUrl = '' }
    else if (this.showMenu) { this.showMenu = false }
    else if (this.selectedMode) { this.selectedMode = false }
    else { this.pathStack.pop() }
  }
  @Monitor('state.currentAccountId')
  accountChanged(): void {
    this.avatarPickerOpen = false
    this.avatarPreview = ''
    this.showAvatar = false
    this.avatarEditing = false
    this.showAvatarSheet = false
    this.permissionSheetField = ''
    this.showMenu = false
    this.closeRemoveMember()
    this.selected = []
    this.conversationSettings.detach()
    this.rules.detach()
  }
  @Builder private pageHeader() {
          if (this.kind === 'info') {
            this.menuHeader(this.backTitle, false)
          } else if (this.kind === 'members' && this.mode !== 'invite') {
            this.menuHeader(this.title(), true)
          } else {
            ContactHeader({ title: this.kind === 'profile' ? '' : this.selectedMode ? $r('app.string.os_team_selected', this.selected.length.toString()) : this.title(),
              centered: this.kind === 'members' || this.groupTextEdit() || this.kind === 'managers',
              titleSize: this.groupTextEdit() || this.kind === 'managers' ? 16 : 14,
              glassAction: this.kind === 'members',
              solidAction: this.groupTextEdit() || (this.kind === 'managers' && this.mode === 'select'),
              showAction: this.kind === 'edit' || (this.kind === 'managers' && this.mode === 'select') ||
                (this.kind === 'members' && this.mode === 'invite') || (this.kind === 'announcement' && this.state.edits(this.teamId)),
              action: (this.selectedMode || this.kind === 'members' || this.groupTextEdit() ||
                (this.kind === 'managers' && this.mode === 'select')) ? $r('app.string.os_done') : $r('app.string.os_save'),
              actionEnabled: this.selectedMode || this.canSave(), onBack: () => this.back(),
              onAction: () => {
                if (this.selectedMode) { this.selectedMode = false }
                else { this.save() }
              } })
          }
  }
  @Builder private avatarAction(title: Resource, icon: Resource, action: () => void) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 16 }) {
        OsIcon({ source: icon, iconSize: 22, tint: $r('app.color.os_text_primary') })
        Text(title).fontSize(16).fontColor($r('app.color.os_text_primary')).maxLines(1)
          .direction(this.ui.direction).textAlign(TextAlign.Start).layoutWeight(1)
      }.direction(this.ui.direction).width('100%')
    }.width('100%').height(64).padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      .backgroundColor(Color.Transparent).borderRadius(0).enabled(!this.avatarBusy).onClick(action)
  }
  @Builder private avatarSheet() {
    Column() {
      this.avatarAction($r('app.string.os_team_shoot'), $r('app.media.os_camera'), () => {
        this.showAvatarSheet = false
        this.pickGroupAvatar(true).catch(() => {})
      })
      Divider().color($r('app.color.os_border')).strokeWidth(0.5).margin({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      this.avatarAction($r('app.string.os_team_album'), $r('app.media.os_team_album'), () => {
        this.showAvatarSheet = false
        this.pickGroupAvatar(false).catch(() => {})
      })
      Divider().color($r('app.color.os_border')).strokeWidth(0.5).margin({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
    }.width('100%').padding({ top: LengthMetrics.vp(8), bottom: LengthMetrics.vp(20) }).direction(this.ui.direction)
  }
  @Builder private sheetContent() {
    if (this.removeSheetOpen) { this.removeMemberSheet() }
    else if (this.permissionSheetField) { this.permissionSheet() }
    else { this.avatarSheet() }
  }
  @Builder private permissionSheet() {
    Column({ space: 12 }) {
      Text(this.permissionSheetField === 'invite' ? $r('app.string.os_invite_permission') : $r('app.string.os_edit_permission'))
        .fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
        .direction(this.ui.direction).textAlign(TextAlign.Center).width('100%')
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(8) })
      Column() {
        if (this.permissionSheetField === 'invite') {
          TeamRuleChoice({ title: $r('app.string.os_admins_only'), teamId: this.teamId, field: 'inviteMode',
            target: V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_MANAGER, rules: this.rules, onSelect: () => {
              this.permissionSheetField = ''
              this.selectRule('inviteMode', V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_MANAGER,
                { inviteMode: V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_MANAGER })
            } })
          TeamRuleChoice({ title: $r('app.string.os_all_members'), teamId: this.teamId, field: 'inviteMode',
            target: V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL, rules: this.rules, onSelect: () => {
              this.permissionSheetField = ''
              this.selectRule('inviteMode', V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL,
                { inviteMode: V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL })
            } })
        } else {
          TeamRuleChoice({ title: $r('app.string.os_admins_only'), teamId: this.teamId, field: 'updateInfoMode',
            target: V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER, rules: this.rules, onSelect: () => {
              this.permissionSheetField = ''
              this.selectRule('updateInfoMode', V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER,
                { updateInfoMode: V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER })
            } })
          TeamRuleChoice({ title: $r('app.string.os_all_members'), teamId: this.teamId, field: 'updateInfoMode',
            target: V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL, rules: this.rules, onSelect: () => {
              this.permissionSheetField = ''
              this.selectRule('updateInfoMode', V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL,
                { updateInfoMode: V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL })
            } })
        }
      }.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), bottom: LengthMetrics.vp(16) })
    }.width('100%').padding({ top: LengthMetrics.vp(8), bottom: LengthMetrics.vp(12) }).direction(this.ui.direction)
  }
  @Builder private removeMemberSheet() {
    Column({ space: 16 }) {
      Text(this.removeKind === 'admin' ? $r('app.string.os_remove_admin_confirm_title', this.removeName) :
        $r('app.string.os_remove_member_title', this.removeName)).fontSize(16).lineHeight(24)
        .fontColor($r('app.color.os_text_primary')).textAlign(TextAlign.Center).width('100%')
        .direction(this.ui.direction).padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      Button($r('app.string.os_remove')).fontSize(16).fontColor($r('app.color.os_danger'))
        .height(40).width('100%').borderRadius(20).backgroundColor($r('app.color.os_surface'))
        .enabled(!this.state.busy).onClick(() => this.confirmRemoveAction())
      Button($r('app.string.os_cancel')).fontSize(16).fontColor($r('app.color.os_text_primary'))
        .height(40).width('100%').borderRadius(20).backgroundColor($r('app.color.os_surface'))
        .onClick(() => this.closeRemoveMember())
    }.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(24), bottom: LengthMetrics.vp(20) })
      .direction(this.ui.direction)
  }
  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        if (this.kind === 'info' || this.kind === 'profile') { OsProfileBackground({ surfaceColor: $r('app.color.os_surface'), scrolling: true, scrollOffset: 0 }) }
        Column() {
          if (this.kind !== 'info' && this.kind !== 'profile') { this.pageHeader() }
          if (this.listsPage()) { this.pageList() }
          else {
            Scroll(this.profileScroller) {
              Column() {
                if (this.kind === 'info') {
                  if (this.state.team(this.teamId)?.isValidTeam) { this.groupInfo() }
                  else if (this.groupSeen || this.state.team(this.teamId) !== undefined) {
                    OsEmpty({ title: $r('app.string.os_group_unavailable') })
                  } else {
                    OsEmpty({ title: $r('app.string.os_load_failed'), loading: this.groupInfoLoading,
                      retry: !this.groupInfoLoading, onRetry: () => this.loadGroupInfo() })
                  }
                } else if (this.kind === 'permissions') { this.permissions() }
                else if (this.kind === 'profile') { this.publicProfile() }
                else { this.formContent() }
              }.width('100%').padding({ top: this.kind === 'info' || this.kind === 'profile' ? 60 : 0, bottom: 40 })
            }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
              .onDidScroll(() => this.updateProfileScroll())
          }
          if (this.kind === 'profile') {
            Row() {
              ContactPrimaryButton({ blue: true, title: this.state.team(this.teamId)?.isValidTeam ? $r('app.string.os_open_group') : $r('app.string.os_join_group_request'),
                buttonEnabled: !this.state.busy && !!this.state.team(this.teamId) &&
                  (this.state.team(this.teamId)?.isValidTeam || this.state.team(this.teamId)?.joinMode !== V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_INVITE),
                onPress: () => { if (this.state.team(this.teamId)?.isValidTeam) { this.openJoinedTeam() } else { this.joinPublicTeam() } } })
            }.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(16) })
          }
        }.direction(this.ui.direction).width('100%').height('100%')
        if (this.kind === 'info' || this.kind === 'profile') {
          OsProfileChrome().hitTestBehavior(HitTestMode.None)
          this.pageHeader()
        }
        if (this.showAvatar) {
          TeamAvatarPanel({ teamId: this.teamId, name: this.state.team(this.teamId)?.name ?? '',
            avatar: this.state.team(this.teamId)?.avatar ?? '',
            editable: this.state.edits(this.teamId),
            onPreview: uri => { if (this.activePage) { this.avatarPreviewUrl = this.state.team(this.teamId)?.avatar ?? ''; this.avatarPreview = uri } },
            onPickerChange: picking => { this.avatarPickerOpen = picking },
            onEditingChange: editing => {
              if (this.activePage && this.showAvatar) { this.avatarEditing = editing }
            }, onClose: () => {
              this.showAvatar = false
              this.avatarEditing = false
              this.avatarPreview = ''
              this.avatarPreviewUrl = ''
            },
            onSave: async url => {
              return this.state.onUpdateTeam(this.teamId, { avatar: url })
            } })
        }
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor(this.kind === 'profile' || this.kind === 'info' ? Color.Transparent : $r('app.color.os_background'))
        .bindSheet(this.showAvatarSheet || this.removeSheetOpen || !!this.permissionSheetField, this.sheetContent, { height: SheetSize.FIT_CONTENT,
          preferType: SheetType.BOTTOM, dragBar: false, showClose: false, radius: { topLeft: 20, topRight: 20 },
          backgroundColor: $r('app.color.os_background'), maskColor: $r('app.color.os_conversation_delete_mask'),
          onDisappear: () => { this.showAvatarSheet = false; this.permissionSheetField = ''; this.closeRemoveMember() } })
    }.hideTitleBar(true).backgroundColor(this.kind === 'profile' || this.kind === 'info' ? $r('app.color.os_surface') : $r('app.color.os_background')).onReady(context => {
      this.pathStack = context.pathStack
      this.backTitle = profileBackTitle(this.pathStack.getAllPathName())
      const params = context.pathInfo.param as ContactRouteParams
      this.teamId = params?.teamId ?? ''
      this.accountId = params?.accountId ?? ''
      this.field = params?.field ?? ''
      this.mode = params?.mode ?? ''
      this.draft = this.kind === 'announcement' ? this.state.team(this.teamId)?.announcement ?? '' :
        this.field === 'name' ? this.state.team(this.teamId)?.name ?? '' : this.field === 'intro' ? this.state.team(this.teamId)?.intro ?? '' :
          this.state.member(this.teamId, this.state.currentAccountId)?.teamNick ?? ''
      if (this.kind === 'groups') { this.state.onLoadTeams?.() }
      if (this.teamId && this.kind !== 'info' && this.kind !== 'profile') { this.state.onLoadTeam(this.teamId) }
      if (this.kind === 'info' || this.kind === 'members' || this.kind === 'managers' || this.kind === 'transfer' || this.kind === 'member' || this.kind === 'permissions' || this.kind === 'edit' || this.kind === 'announcement') { this.state.onLoadMembers?.(this.teamId) }
      if (this.mode === 'invite') { this.state.onLoadContacts?.() }
      this.refreshLists()
    }).onWillShow(() => {
      this.activePage = true
      this.updateWindowSurface()
    }).onShown(() => {
      this.activePage = true
      if (this.kind === 'profile') { this.loadPublicProfile() }
      if ((this.kind === 'info' || this.kind === 'permissions') && this.teamId) { this.rules.attach(this.teamId, this.state.team(this.teamId)?.teamType ?? V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL) }
      this.updateWindowSurface()
      if (this.kind === 'info' && this.teamId) {
        this.loadGroupInfo()
      }
    }).onHidden(() => this.hidePage()).onBackPressed(() => {
      if (this.removeSheetOpen || this.permissionSheetField || this.showAvatarSheet || this.showAvatar || this.showMenu || this.selectedMode) { this.back(); return true }
      return false
    })
  }
}

@Builder export function CreateDiscussionBuilder() { CreateTeamPage({ discussion: true }) }
@Builder export function MyGroupsBuilder() { TeamPage({ kind: 'groups' }) }
@Builder export function CreateGroupBuilder() { CreateTeamPage() }
@Builder export function GroupInfoBuilder() { TeamPage({ kind: 'info' }) }
@Builder export function GroupMembersBuilder() { TeamPage({ kind: 'members' }) }
@Builder export function GroupEditBuilder() { TeamPage({ kind: 'edit' }) }
@Builder export function GroupManagersBuilder() { TeamPage({ kind: 'managers' }) }
@Builder export function GroupPermissionsBuilder() { TeamPage({ kind: 'permissions' }) }
@Builder export function GroupTransferBuilder() { TeamPage({ kind: 'transfer' }) }
@Builder export function GroupMemberBuilder() { ContactProfilePage() }
@Builder export function SearchGroupBuilder() { IdentitySearchPage({ kind: 'group' }) }
@Builder export function GroupProfileBuilder() { TeamPage({ kind: 'profile' }) }
@Builder export function GroupAnnouncementBuilder() { TeamPage({ kind: 'announcement' }) }
