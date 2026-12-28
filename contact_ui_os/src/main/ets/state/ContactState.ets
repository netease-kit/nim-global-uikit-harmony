import { common } from '@kit.AbilityKit'
import { promptAction } from '@kit.ArkUI'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileIo } from '@kit.CoreFileKit'
import { ChatCore, osIsDiscussionTeam, osDisplayName, osDisplayAvatar, osAvatarName, osPersonSearch } from '@nimkit-overseas/chat_core_os'
import { V2NIMLoginStatus, V2NIMFriendAddRejection, V2NIMFriendAddMode, V2NIMUserStatus, V2NIMDataSyncState, V2NIMDataSyncType, V2NIMTeamType, V2NIMTeamJoinMode, V2NIMTeamAgreeMode, V2NIMTeamChatBannedMode, V2NIMTeamJoinActionType, V2NIMTeamJoinActionStatus, V2NIMFriendAddApplicationStatus, V2NIMMessage, V2NIMMessageType, V2NIMFriend, V2NIMUser, V2NIMTeam, V2NIMTeamMember, V2NIMFriendAddApplication,
  V2NIMTeamJoinActionInfo, V2NIMUserUpdateParams, V2NIMUpdateTeamInfoParams,
  V2NIMCreateTeamParams, V2NIMTeamMemberRole, V2NIMTeamInviteMode, V2NIMTeamUpdateInfoMode, V2NIMTeamUpdateExtensionMode } from '@nimsdk/base'

/** 页面间只传稳定 ID 与编辑字段，不传 SDK 实例或实体快照。 */
export class ContactRouteParams {
  accountId: string = ''
  conversationId: string = ''
  messageClientId: string = ''
  teamId: string = ''
  field: string = ''
  mode: string = ''
  constructor(accountId: string = '', teamId: string = '', field: string = '') {
    this.accountId = accountId
    this.teamId = teamId
    this.field = field
  }
}

/** 原生实体状态与本模块业务动作；所有 SDK 访问直接使用 ChatCore.sdk。 */
@ObservedV2
export class ContactState {
  private static sharedInstance?: ContactState
  static get shared(): ContactState {
    if (!ContactState.sharedInstance) { ContactState.sharedInstance = new ContactState() }
    return ContactState.sharedInstance
  }
  @Trace friends: V2NIMFriend[] = []
  @Trace users: V2NIMUser[] = []
  @Trace teams: V2NIMTeam[] = []
  @Trace members: V2NIMTeamMember[] = []
  @Trace applicationUnreadCount: number = 0
  /** Friend Requests 入口只展示好友申请未读，避免把群申请未读算到该入口。 */
  @Trace friendApplicationUnreadCount: number = 0
  @Trace friendApplications: V2NIMFriendAddApplication[] = []
  @Trace teamApplications: V2NIMTeamJoinActionInfo[] = []
  @Trace blockedAccountIds: string[] = []
  @Trace userStatuses: V2NIMUserStatus[] = []
  @Computed get onlineAccountIds(): string[] {
    return Array.from(new Set<string>(this.userStatuses.filter(status => status.statusType === 1).map(status => status.accountId)))
  }
  @Trace sharedContentAccountIds: string[] = []
  /** 完整本地结果仍持 SDK 原生消息；完成标记不能从空数组推断。 */
  @Trace sharedMessages: Map<string, V2NIMMessage[]> = new Map<string, V2NIMMessage[]>()
  @Trace sharedLoading: Set<string> = new Set<string>()
  @Trace sharedFailed: Set<string> = new Set<string>()
  @Trace sharedQueryComplete: Set<string> = new Set<string>()
  @Trace currentAccountId: string = ''
  @Trace loading: boolean = false
  @Trace failed: boolean = false
  @Trace busy: boolean = false
  @Trace foundUser: V2NIMUser | undefined = undefined
  @Trace foundTeam: V2NIMTeam | undefined = undefined
  @Trace failedInviteeAccountIds: string[] = []
  @Trace pendingTeamAvatar: string = ''

  private attached: boolean = false
  private session: number = 0
  private requests: Map<string, number> = new Map<string, number>()
  private userVersions: Map<string, number> = new Map<string, number>()
  private watchedTeams: Set<string> = new Set<string>()
  private subscribed: Set<string> = new Set<string>()
  private createDraftVersion: number = 0
  @Trace operationFailed: boolean = false

  private friendChanged: (friend: V2NIMFriend) => void = () => {}
  private friendAdded: (friend: V2NIMFriend) => void = () => {}
  private friendDeleted: (accountId: string) => void = () => {}
  private userChanged: (users: V2NIMUser[]) => void = () => {}
  private blockAdded: (user: V2NIMUser) => void = () => {}
  private blockRemoved: (accountId: string) => void = () => {}
  private friendApplicationChanged: (application: V2NIMFriendAddApplication) => void = () => {}
  private friendApplicationRejected: (rejection: V2NIMFriendAddRejection) => void = () => {}
  private teamApplicationChanged: (application: V2NIMTeamJoinActionInfo) => void = () => {}
  private teamChanged: (team: V2NIMTeam) => void = () => {}
  private teamRemoved: (team: V2NIMTeam) => void = () => {}
  private membersChanged: (members: V2NIMTeamMember[]) => void = () => {}
  private membersRemoved: (members: V2NIMTeamMember[]) => void = () => {}
  private membersKicked: (operator: string, members: V2NIMTeamMember[]) => void = () => {}
  private presenceChanged: (statuses: V2NIMUserStatus[]) => void = () => {}
  private syncFinished: () => void = () => {}
  private loginChanged: (status: V2NIMLoginStatus) => void = () => {}
  private dataSync: (type: V2NIMDataSyncType, state: V2NIMDataSyncState) => void = () => {}

  /** Sample 在登录后挂载、退出前卸载；同账号重复挂载不重复注册。 */
  attach(): void {
    const account = ChatCore.sdk.loginService.getLoginUser()
    if (this.attached && this.currentAccountId === account) { return }
    this.detach()
    if (!account) { return }
    this.currentAccountId = account
    this.attached = true
    const epoch = this.session
    this.friendChanged = (friend: V2NIMFriend): void => { if (this.current(epoch)) { this.handleFriendChanged(friend) } }
    // SDK 同意申请后会异步更新本地申请状态；好友添加成功事件触发时本地状态已落库，需要再次刷新申请列表。
    this.friendAdded = (friend: V2NIMFriend): void => { if (this.current(epoch)) { this.handleFriendChanged(friend); this.onLoadApplications() } }
    this.friendDeleted = (accountId: string): void => { if (this.current(epoch)) { this.handleFriendDeleted(accountId) } }
    this.userChanged = (users: V2NIMUser[]): void => { if (this.current(epoch)) { this.handleUserChanged(users) } }
    this.blockAdded = (user: V2NIMUser): void => { if (this.current(epoch)) { this.handleBlockAdded(user) } }
    this.blockRemoved = (accountId: string): void => { if (this.current(epoch)) { this.handleBlockRemoved(accountId) } }
    this.friendApplicationChanged = (application: V2NIMFriendAddApplication): void => { if (this.current(epoch)) { this.handleFriendApplicationChanged(application) } }
    this.friendApplicationRejected = (rejection: V2NIMFriendAddRejection): void => { if (this.current(epoch)) { this.handleFriendApplicationRejected(rejection) } }
    this.teamApplicationChanged = (application: V2NIMTeamJoinActionInfo): void => { if (this.current(epoch)) { this.handleTeamApplicationChanged(application) } }
    this.teamChanged = (team: V2NIMTeam): void => { if (this.current(epoch)) { this.handleTeamChanged(team) } }
    this.teamRemoved = (team: V2NIMTeam): void => { if (this.current(epoch)) { this.handleTeamRemoved(team) } }
    this.membersChanged = (members: V2NIMTeamMember[]): void => { if (this.current(epoch)) { this.handleMembersChanged(members) } }
    this.membersRemoved = (members: V2NIMTeamMember[]): void => { if (this.current(epoch)) { this.handleMembersRemoved(members) } }
    this.membersKicked = (operator: string, members: V2NIMTeamMember[]): void => { if (this.current(epoch)) { this.handleMembersKicked(operator, members) } }
    this.presenceChanged = (statuses: V2NIMUserStatus[]): void => { if (this.current(epoch)) { this.handlePresenceChanged(statuses) } }
    this.syncFinished = (): void => { if (this.current(epoch)) { this.handleSyncFinished() } }
    this.loginChanged = (status: V2NIMLoginStatus): void => { if (this.attached && this.session === epoch) { this.handleLoginChanged(status) } }
    this.dataSync = (type: V2NIMDataSyncType, state: V2NIMDataSyncState): void => { if (this.current(epoch)) { this.handleDataSync(type, state) } }
    ChatCore.sdk.friendService!.on('onFriendAdded', this.friendAdded)
    ChatCore.sdk.friendService!.on('onFriendInfoChanged', this.friendChanged)
    ChatCore.sdk.friendService!.on('onFriendDeleted', this.friendDeleted)
    ChatCore.sdk.friendService!.on('onFriendAddApplication', this.friendApplicationChanged)
    ChatCore.sdk.friendService!.on('onFriendAddRejected', this.friendApplicationRejected)
    ChatCore.sdk.userService!.on('onUserProfileChanged', this.userChanged)
    ChatCore.sdk.userService!.on('onBlockListAdded', this.blockAdded)
    ChatCore.sdk.userService!.on('onBlockListRemoved', this.blockRemoved)
    ChatCore.sdk.teamService!.on('onTeamCreated', this.teamChanged)
    ChatCore.sdk.teamService!.on('onTeamJoined', this.teamChanged)
    ChatCore.sdk.teamService!.on('onTeamInfoUpdated', this.teamChanged)
    ChatCore.sdk.teamService!.on('onTeamDismissed', this.teamRemoved)
    ChatCore.sdk.teamService!.on('onTeamLeft', this.teamRemoved)
    ChatCore.sdk.teamService!.on('onTeamMemberJoined', this.membersChanged)
    ChatCore.sdk.teamService!.on('onTeamMemberInfoUpdated', this.membersChanged)
    ChatCore.sdk.teamService!.on('onTeamMemberLeft', this.membersRemoved)
    ChatCore.sdk.teamService!.on('onTeamMemberKicked', this.membersKicked)
    ChatCore.sdk.teamService!.on('onReceiveTeamJoinActionInfo', this.teamApplicationChanged)
    ChatCore.sdk.teamService!.on('onSyncFinished', this.syncFinished)
    this.onLoadApplicationUnread()
    ChatCore.sdk.subscriptionService.on('onUserStatusChanged', this.presenceChanged)
    ChatCore.sdk.loginService.on('onDataSync', this.dataSync)
    ChatCore.sdk.loginService.on('onLoginStatus', this.loginChanged)
    this.onLoadContacts()
    this.onLoadBlocked()
    this.onLoadTeams()
    this.onLoadProfile(account)
  }

  detach(): void {
    const hadListeners = this.attached
    const account = this.currentAccountId
    const subscriptions = Array.from(this.subscribed)
    this.attached = false
    this.session++
    this.requests.clear()
    this.pendingLoads.clear()
    this.subscribed.clear()
    if (hadListeners) {
      try {
        ChatCore.sdk.friendService!.off('onFriendAdded', this.friendAdded)
        ChatCore.sdk.friendService!.off('onFriendInfoChanged', this.friendChanged)
        ChatCore.sdk.friendService!.off('onFriendDeleted', this.friendDeleted)
        ChatCore.sdk.friendService!.off('onFriendAddApplication', this.friendApplicationChanged)
        ChatCore.sdk.friendService!.off('onFriendAddRejected', this.friendApplicationRejected)
        ChatCore.sdk.userService!.off('onUserProfileChanged', this.userChanged)
        ChatCore.sdk.userService!.off('onBlockListAdded', this.blockAdded)
        ChatCore.sdk.userService!.off('onBlockListRemoved', this.blockRemoved)
        ChatCore.sdk.teamService!.off('onTeamCreated', this.teamChanged)
        ChatCore.sdk.teamService!.off('onTeamJoined', this.teamChanged)
        ChatCore.sdk.teamService!.off('onTeamInfoUpdated', this.teamChanged)
        ChatCore.sdk.teamService!.off('onTeamDismissed', this.teamRemoved)
        ChatCore.sdk.teamService!.off('onTeamLeft', this.teamRemoved)
        ChatCore.sdk.teamService!.off('onTeamMemberJoined', this.membersChanged)
        ChatCore.sdk.teamService!.off('onTeamMemberInfoUpdated', this.membersChanged)
        ChatCore.sdk.teamService!.off('onTeamMemberLeft', this.membersRemoved)
        ChatCore.sdk.teamService!.off('onTeamMemberKicked', this.membersKicked)
        ChatCore.sdk.teamService!.off('onReceiveTeamJoinActionInfo', this.teamApplicationChanged)
        ChatCore.sdk.teamService!.off('onSyncFinished', this.syncFinished)
        ChatCore.sdk.subscriptionService.off('onUserStatusChanged', this.presenceChanged)
        ChatCore.sdk.loginService.off('onDataSync', this.dataSync)
        ChatCore.sdk.loginService.off('onLoginStatus', this.loginChanged)
        if (ChatCore.sdk.loginService.getLoginUser() === account) {
          for (let offset = 0; offset < subscriptions.length; offset += 100) {
            ChatCore.sdk.subscriptionService.unsubscribeUserStatus({ accountIds: subscriptions.slice(offset, offset + 100) }).catch(() => {})
          }
        }
      } catch (_) { /* SDK 已销毁时仍完成本地状态清理。 */ }
    }
    this.friends = []
    this.users = []
    this.teams = []
    this.members = []
    this.friendApplications = []
    this.teamApplications = []
    this.blockedAccountIds = []
    this.userStatuses = []
    this.watchedTeams.clear()
    this.sharedContentAccountIds = []
    this.sharedMessages = new Map<string, V2NIMMessage[]>()
    this.sharedLoading = new Set<string>()
    this.sharedFailed = new Set<string>()
    this.sharedQueryComplete = new Set<string>()
    this.foundUser = undefined
    this.foundTeam = undefined
    this.failedInviteeAccountIds = []
    this.userVersions.clear()
    this.applicationUnreadCount = 0
    this.friendApplicationUnreadCount = 0
    this.currentAccountId = ''
    this.loading = false
    this.failed = false
    this.busy = false
    this.operationFailed = false
    this.resetCreateTeamDraft()
  }
  private current(epoch: number): boolean {
    if (!this.attached || epoch !== this.session || !this.currentAccountId) { return false }
    try { return ChatCore.sdk.loginService.getLoginUser() === this.currentAccountId } catch (_) { return false }
  }
  private next(key: string): number {
    const request = (this.requests.get(key) ?? 0) + 1
    this.requests.set(key, request)
    return request
  }
  private accepts(epoch: number, key: string, request: number): boolean {
    return this.current(epoch) && this.requests.get(key) === request
  }
  private beginMutation(): number | undefined {
    if (this.busy || !this.current(this.session)) { return undefined }
    this.busy = true
    this.operationFailed = false
    return this.session
  }
  private endMutation(epoch: number): void { if (this.current(epoch)) { this.busy = false } }
  private error(epoch: number): void {
    if (!this.current(epoch)) { return }
    this.operationFailed = true
    promptAction.showToast({ message: $r('app.string.os_operation_failed') })
  }
  private success(epoch: number, title: Resource = $r('app.string.os_operation_succeeded')): void {
    if (this.current(epoch)) { promptAction.showToast({ message: title }) }
  }
  private deny(): false {
    promptAction.showToast({ message: $r('app.string.os_permission_denied') })
    return false
  }
  private mergeUsers(users: V2NIMUser[]): void {
    const index = new Map<string, V2NIMUser>()
    this.users.forEach(user => index.set(user.accountId, user))
    users.forEach(user => index.set(user.accountId, user))
    this.users = Array.from(index.values())
  }
  private mergeTeams(teams: V2NIMTeam[]): void {
    const index = new Map<string, V2NIMTeam>()
    this.teams.forEach(team => index.set(team.teamId, team))
    teams.forEach(team => index.set(team.teamId, team))
    this.teams = Array.from(index.values())
  }
  private mergeMembers(members: V2NIMTeamMember[]): void {
    const index = new Map<string, V2NIMTeamMember>()
    this.members.forEach(member => index.set(`${member.teamId}:${member.accountId}`, member))
    members.forEach(member => index.set(`${member.teamId}:${member.accountId}`, member))
    this.members = Array.from(index.values())
  }
  private handleFriendChanged = (friend: V2NIMFriend): void => {
    if (!this.current(this.session)) { return }
    this.next('contacts')
    this.next(`friend:${friend.accountId}`)
    this.friends = this.friends.filter(item => item.accountId !== friend.accountId).concat([friend])
    if (this.pendingLoads.has('contacts')) { this.onLoadContacts() }
    if (friend.userProfile) { this.userChanged([friend.userProfile]) }
  }
  private handleFriendDeleted = (accountId: string): void => {
    if (!this.current(this.session)) { return }
    this.next('contacts')
    this.next(`friend:${accountId}`)
    const profile = this.friend(accountId)?.userProfile
    if (profile) { this.mergeUsers([profile]) }
    this.friends = this.friends.filter(item => item.accountId !== accountId)
    if (this.pendingLoads.has('contacts')) { this.onLoadContacts() }
  }
  private handleUserChanged = (users: V2NIMUser[]): void => {
    if (!this.current(this.session)) { return }
    users.forEach(user => this.userVersions.set(user.accountId, (this.userVersions.get(user.accountId) ?? 0) + 1))
    this.mergeUsers(users)
  }
  private handleBlockAdded = (user: V2NIMUser): void => {
    if (!this.current(this.session)) { return }
    this.next('blocked')
    this.mergeUsers([user])
    if (!this.blockedAccountIds.includes(user.accountId)) { this.blockedAccountIds = this.blockedAccountIds.concat([user.accountId]) }
  }
  private handleBlockRemoved = (accountId: string): void => {
    if (!this.current(this.session)) { return }
    this.next('blocked')
    this.blockedAccountIds = this.blockedAccountIds.filter(id => id !== accountId)
  }
  private handleFriendApplicationChanged = (_application: V2NIMFriendAddApplication): void => { if (this.current(this.session)) { this.onLoadApplications() } }
  private handleFriendApplicationRejected = (_rejection: V2NIMFriendAddRejection): void => { if (this.current(this.session)) { this.onLoadApplications() } }
  private handleTeamApplicationChanged = (_application: V2NIMTeamJoinActionInfo): void => { if (this.current(this.session)) { this.onLoadApplications() } }
  private handleTeamChanged = (team: V2NIMTeam): void => {
    if (!this.current(this.session)) { return }
    this.next('teams')
    this.next(`team:${team.teamId}`)
    this.mergeTeams([team])
    if (this.pendingLoads.has('teams')) { this.onLoadTeams() }
    if (team.isValidTeam && this.watchedTeams.has(team.teamId)) { this.onLoadMembers(team.teamId) }
  }
  private handleTeamRemoved = (team: V2NIMTeam): void => {
    if (!this.current(this.session)) { return }
    this.next('teams')
    this.next(`team:${team.teamId}`)
    this.next(`members:${team.teamId}`)
    this.teams = this.teams.filter(item => item.teamId !== team.teamId)
    this.members = this.members.filter(item => item.teamId !== team.teamId)
    if (this.pendingLoads.has('teams')) { this.onLoadTeams() }
  }
  private handleMembersChanged = (members: V2NIMTeamMember[]): void => {
    if (!this.current(this.session)) { return }
    const teams = new Set<string>()
    members.forEach(member => teams.add(member.teamId))
    teams.forEach(id => this.next(`members:${id}`))
    this.mergeMembers(members)
    teams.forEach(id => { if (this.pendingLoads.has(`members:${id}`)) { this.onLoadMembers(id) } })
    this.loadUserProfiles(members.map(member => member.accountId), this.session)
  }
  private handleMembersRemoved = (members: V2NIMTeamMember[]): void => {
    if (!this.current(this.session)) { return }
    const keys = new Set<string>()
    members.forEach(member => { keys.add(`${member.teamId}:${member.accountId}`); this.next(`members:${member.teamId}`) })
    this.members = this.members.filter(member => !keys.has(`${member.teamId}:${member.accountId}`))
    const teams = new Set<string>(members.map(member => member.teamId))
    teams.forEach(id => { if (this.pendingLoads.has(`members:${id}`)) { this.onLoadMembers(id) } })
  }
  private handleMembersKicked = (_operator: string, members: V2NIMTeamMember[]): void => { this.membersRemoved(members) }
  private handlePresenceChanged = (statuses: V2NIMUserStatus[]): void => {
    if (!this.current(this.session)) { return }
    const native = new Map<string, V2NIMUserStatus>()
    this.userStatuses.forEach(status => native.set(`${status.accountId}:${status.clientType}`, status))
    statuses.forEach(status => {
      const key = `${status.accountId}:${status.clientType}`
      if ((native.get(key)?.publishTime ?? 0) <= status.publishTime) { native.set(key, status) }
    })
    this.userStatuses = Array.from(native.values())
  }
  private handleLoginChanged = (status: V2NIMLoginStatus): void => {
    if (status === V2NIMLoginStatus.V2NIM_LOGIN_STATUS_LOGOUT) { this.detach() }
    else if (status === V2NIMLoginStatus.V2NIM_LOGIN_STATUS_LOGINED && ChatCore.sdk.loginService.getLoginUser() !== this.currentAccountId) { this.attach() }
  }
  private handleSyncFinished = (): void => {
    if (!this.current(this.session)) { return }
    this.onLoadContacts()
    this.onLoadTeams()
    this.onLoadBlocked()
  }
  private handleDataSync = (_type: V2NIMDataSyncType, state: V2NIMDataSyncState): void => {
    if (state === V2NIMDataSyncState.V2NIM_DATA_SYNC_STATE_COMPLETED) { this.syncFinished() }
  }

  private pendingLoads: Map<string, number> = new Map<string, number>()
  private startLoad(key: string): number {
    const request = this.next(key)
    this.pendingLoads.set(key, request)
    this.loading = true
    this.failed = false
    return request
  }
  private endLoad(epoch: number, key: string, request: number): void {
    if (this.current(epoch) && this.pendingLoads.get(key) === request) {
      this.pendingLoads.delete(key)
      this.loading = this.pendingLoads.size > 0
    }
  }
  private async loadUserProfiles(accountIds: string[], epoch: number, cloud: boolean = false): Promise<void> {
    const ids = Array.from(new Set<string>(accountIds)).filter(id => id.length > 0)
    for (let offset = 0; offset < ids.length && this.current(epoch); offset += 150) {
      const batch = ids.slice(offset, offset + 150)
      const versions = new Map<string, number>()
      batch.forEach(id => {
        const version = (this.userVersions.get(id) ?? 0) + 1
        this.userVersions.set(id, version)
        versions.set(id, version)
      })
      try {
        const users = cloud ? await ChatCore.sdk.userService!.getUserListFromCloud(batch) : await ChatCore.sdk.userService!.getUserList(batch)
        if (!this.current(epoch)) { return }
        this.mergeUsers(users.filter(user => versions.get(user.accountId) === (this.userVersions.get(user.accountId) ?? 0)))
      } catch (_) { this.error(epoch); return }
    }
  }
  async onLoadContacts(): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch)) { return }
    const request = this.startLoad('contacts')
    try {
      const friends = await ChatCore.sdk.friendService!.getFriendList()
      if (!this.accepts(epoch, 'contacts', request)) { return }
      this.friends = friends
      this.loadUserProfiles(friends.map(friend => friend.accountId), epoch)
    } catch (_) { if (this.accepts(epoch, 'contacts', request)) { this.failed = true; this.error(epoch) } }
    finally { this.endLoad(epoch, 'contacts', request) }
  }
  async onLoadProfile(accountId: string): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch) || !accountId) { return }
    await this.loadUserProfiles([accountId], epoch, true)
    if (!this.current(epoch)) { return }
    const key = `friend:${accountId}`
    const request = this.next(key)
    try {
      const friends = await ChatCore.sdk.friendService!.getFriendByIds([accountId])
      if (this.accepts(epoch, key, request)) {
        this.friends = this.friends.filter(friend => friend.accountId !== accountId).concat(friends)
      }
    } catch (_) { this.error(epoch) }
    if (!this.current(epoch)) { return }
    await this.onObservePresence(accountId)
  }

  /** 滚动可见行只订阅状态，绝不再强制取资料/好友并触发整表重排。 */
  async onObservePresence(accountId: string): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch) || !accountId || accountId === this.currentAccountId || this.subscribed.has(accountId)) { return }
    this.subscribed.add(accountId)
    try {
      const failed = await ChatCore.sdk.subscriptionService.subscribeUserStatus({ accountIds: [accountId], duration: 86400, immediateSync: true })
      if (this.current(epoch) && failed.includes(accountId)) { this.subscribed.delete(accountId) }
    } catch (_) { if (this.current(epoch)) { this.subscribed.delete(accountId) } }
  }
  async onFindUser(accountId: string): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch) || !accountId.trim()) { return }
    const request = this.startLoad('findUser')
    this.foundUser = undefined
    const version = (this.userVersions.get(accountId.trim()) ?? 0) + 1
    this.userVersions.set(accountId.trim(), version)
    try {
      const users = await ChatCore.sdk.userService!.getUserListFromCloud([accountId.trim()])
      if (!this.accepts(epoch, 'findUser', request)) { return }
      if (this.userVersions.get(accountId.trim()) === version) { this.mergeUsers(users) }
      this.foundUser = users.find(user => user.accountId === accountId.trim())
      if (users.length === 0) { this.success(epoch, $r('app.string.os_no_user_found')) }
    } catch (_) { if (this.accepts(epoch, 'findUser', request)) { this.failed = true; this.error(epoch) } }
    finally { this.endLoad(epoch, 'findUser', request) }
  }
  async onLoadBlocked(): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch)) { return }
    const request = this.startLoad('blocked')
    try {
      const ids = await ChatCore.sdk.userService!.getBlockList()
      if (!this.accepts(epoch, 'blocked', request)) { return }
      this.blockedAccountIds = ids
      this.loadUserProfiles(ids, epoch)
    } catch (_) { if (this.accepts(epoch, 'blocked', request)) { this.failed = true; this.error(epoch) } }
    finally { this.endLoad(epoch, 'blocked', request) }
  }
  async onClearApplications(team: boolean): Promise<boolean> {
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    // SDK clear和在途列表读取必须有先后边界，不能清空后被旧响应填回。
    this.next('applications')
    this.next('applicationUnread')
    try {
      if (team) { await ChatCore.sdk.teamService!.clearAllTeamJoinActionInfo() }
      else { await ChatCore.sdk.friendService!.clearAllAddApplication() }
      if (!this.current(epoch)) { return false }
      this.next('applications')
      if (team) { this.teamApplications = [] } else { this.friendApplications = [] }
      await this.onLoadApplicationUnread()
      return this.current(epoch)
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onLoadApplicationUnread(): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch)) { return }
    const request = this.next('applicationUnread')
    try {
      const counts = await Promise.all([ChatCore.sdk.friendService!.getAddApplicationUnreadCount(),
        ChatCore.sdk.teamService!.getTeamJoinActionInfoUnreadCount()])
      if (this.accepts(epoch, 'applicationUnread', request)) {
        this.friendApplicationUnreadCount = counts[0]
        this.applicationUnreadCount = counts[0] + counts[1]
      }
    } catch (_) { console.warn('NovaChat verification unread count unavailable') }
  }

  async onLoadApplications(markRead: boolean = false): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch)) { return }
    const request = this.startLoad('applications')
    const friends: V2NIMFriendAddApplication[] = []
    const teams: V2NIMTeamJoinActionInfo[] = []
    try {
      let offset = 0
      while (this.accepts(epoch, 'applications', request)) {
        const result = await ChatCore.sdk.friendService!.getAddApplicationList({ offset: offset, limit: 100, status: [] })
        if (!this.accepts(epoch, 'applications', request)) { return }
        result.infos.forEach(info => friends.push(info))
        if (result.finished) { break }
        if (result.offset === offset) { throw new Error('Friend application cursor did not advance') }
        offset = result.offset
      }
      offset = 0
      while (this.accepts(epoch, 'applications', request)) {
        const result = await ChatCore.sdk.teamService!.getTeamJoinActionInfoList({ offset: offset, limit: 100 })
        if (!this.accepts(epoch, 'applications', request)) { return }
        result.infos.forEach(info => teams.push(info))
        if (result.finished) { break }
        if (result.offset === offset) { throw new Error('Team application cursor did not advance') }
        offset = result.offset
      }
      if (!this.accepts(epoch, 'applications', request)) { return }
      this.friendApplications = friends
      this.teamApplications = teams
      const applicationAccounts = friends.map(item => item.applicantAccountId === this.currentAccountId ? item.recipientAccountId : item.applicantAccountId)
      teams.forEach(item => {
        if (item.operatorAccountId) { applicationAccounts.push(item.operatorAccountId) }
        if (item.fromAccountId) { applicationAccounts.push(item.fromAccountId) }
        if (item.targetAccountId) { applicationAccounts.push(item.targetAccountId) }
      })
      this.loadUserProfiles(applicationAccounts, epoch)
      const teamIds = Array.from(new Set<string>(teams.map(item => item.teamId)))
      for (const teamId of teamIds) {
        if (!this.current(epoch)) { return }
        await this.onLoadTeam(teamId)
        if (this.team(teamId)?.isValidTeam) { await this.loadSelfMember(teamId, epoch) }
      }
      if (this.accepts(epoch, 'applications', request)) {
        if (markRead) {
          // 仅用户进入验证页时标读；后台刷新和SDK回调不得吞掉未读。
          this.next('applicationUnread')
          await ChatCore.sdk.friendService!.setAddApplicationRead()
          if (!this.current(epoch)) { return }
          await ChatCore.sdk.teamService!.setTeamJoinActionInfoRead()
          if (this.current(epoch)) { this.applicationUnreadCount = 0; this.friendApplicationUnreadCount = 0 }
        } else { await this.onLoadApplicationUnread() }
      }
    } catch (_) { if (this.accepts(epoch, 'applications', request)) { this.failed = true; this.error(epoch) } }
    finally { this.endLoad(epoch, 'applications', request) }
  }
  async onLoadTeams(): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch)) { return }
    const request = this.startLoad('teams')
    try {
      const teams = await ChatCore.sdk.teamService!.getJoinedTeamList()
      if (!this.accepts(epoch, 'teams', request)) { return }
      const joined = new Set<string>(teams.map(team => team.teamId))
      this.teams = this.teams.filter(team => !team.isValidTeam && !joined.has(team.teamId)).concat(teams)
    } catch (_) { if (this.accepts(epoch, 'teams', request)) { this.failed = true; this.error(epoch) } }
    finally { this.endLoad(epoch, 'teams', request) }
  }
  async onLoadTeam(teamId: string): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch) || !teamId) { return }
    this.watchedTeams.add(teamId)
    const key = `team:${teamId}`
    const request = this.next(key)
    try {
      const team = await ChatCore.sdk.teamService!.getTeamInfo(teamId, this.teamType(teamId))
      if (this.accepts(epoch, key, request)) { this.mergeTeams([team]) }
    } catch (_) { if (this.accepts(epoch, key, request)) { this.error(epoch) } }
  }
  async onFindTeam(teamId: string): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch) || !teamId.trim()) { return }
    const request = this.startLoad('findTeam')
    this.foundTeam = undefined
    try {
      const team = await ChatCore.sdk.teamService!.getTeamInfoFromCloud(teamId.trim(), this.teamType(teamId.trim()))
      if (this.accepts(epoch, 'findTeam', request)) { this.mergeTeams([team]); this.foundTeam = team }
    } catch (_) { if (this.accepts(epoch, 'findTeam', request)) { this.failed = true; this.error(epoch) } }
    finally { this.endLoad(epoch, 'findTeam', request) }
  }
  private teamType(teamId: string): V2NIMTeamType { return this.team(teamId)?.teamType ?? V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL }
  private async loadSelfMember(teamId: string, epoch: number): Promise<void> {
    try {
      const members = await ChatCore.sdk.teamService!.getTeamMemberListByIds(teamId, this.teamType(teamId), [this.currentAccountId])
      if (this.current(epoch)) { this.mergeMembers(members) }
    } catch (_) { this.error(epoch) }
  }
  async onLoadMembers(teamId: string): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch) || !teamId) { return }
    this.watchedTeams.add(teamId)
    const key = `members:${teamId}`
    const request = this.startLoad(key)
    try {
      // 先确认本人原生角色，不等待数千成员分页结束才开放合法操作。
      const self = await ChatCore.sdk.teamService!.getTeamMemberListByIds(teamId, this.teamType(teamId), [this.currentAccountId])
      if (!this.accepts(epoch, key, request)) { return }
      this.members = this.members.filter(member => member.teamId !== teamId || member.accountId !== this.currentAccountId).concat(self)
      let token = ''
      const members: V2NIMTeamMember[] = []
      while (this.accepts(epoch, key, request)) {
        const result = await ChatCore.sdk.teamService!.getTeamMemberList(teamId, this.teamType(teamId), { limit: 100, nextToken: token })
        if (!this.accepts(epoch, key, request)) { return }
        result.memberList.forEach(member => members.push(member))
        if (result.finished) { break }
        if (!result.nextToken || result.nextToken === token) { throw new Error('Team member cursor did not advance') }
        token = result.nextToken
      }
      if (!this.accepts(epoch, key, request)) { return }
      this.members = this.members.filter(member => member.teamId !== teamId).concat(members)
      this.loadUserProfiles(members.map(member => member.accountId), epoch)
    } catch (_) { if (this.accepts(epoch, key, request)) { this.failed = true; this.error(epoch) } }
    finally { this.endLoad(epoch, key, request) }
  }
  async loadSharedContent(conversationId: string, accountId: string = ''): Promise<void> {
    const epoch = this.session
    if (!this.current(epoch) || !conversationId) { return }
    const key = `shared:${conversationId}`
    const request = this.next(key)
    this.sharedLoading.add(conversationId)
    this.sharedFailed.delete(conversationId)
    this.sharedQueryComplete.delete(conversationId)
    const messages = new Map<string, V2NIMMessage>()
    try {
      let token = ''
      while (this.accepts(epoch, key, request)) {
        const result = await ChatCore.sdk.messageService!.searchLocalMessages({ conversationId: conversationId,
          messageTypes: [V2NIMMessageType.V2NIM_MESSAGE_TYPE_IMAGE, V2NIMMessageType.V2NIM_MESSAGE_TYPE_VIDEO, V2NIMMessageType.V2NIM_MESSAGE_TYPE_FILE],
          limit: 100, pageToken: token })
        if (!this.accepts(epoch, key, request)) { return }
        result.items.forEach(item => {
          if (item.conversationId === conversationId) { item.messages.forEach(message => messages.set(message.messageClientId, message)) }
        })
        if (!result.hasMore) { break }
        if (!result.nextPageToken || result.nextPageToken === token) { throw new Error('Shared content cursor did not advance') }
        token = result.nextPageToken
      }
      if (!this.accepts(epoch, key, request)) { return }
      this.sharedMessages.set(conversationId, Array.from(messages.values()))
      this.sharedQueryComplete.add(conversationId)
      if (accountId && messages.size > 0 && !this.sharedContentAccountIds.includes(accountId)) { this.sharedContentAccountIds = this.sharedContentAccountIds.concat([accountId]) }
    } catch (_) {
      if (this.accepts(epoch, key, request)) { this.sharedFailed.add(conversationId); this.error(epoch) }
    } finally { if (this.accepts(epoch, key, request)) { this.sharedLoading.delete(conversationId) } }
  }

  async onApplyFriend(accountId: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!accountId || accountId === this.currentAccountId || this.friend(accountId)) { return false }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.friendService!.addFriend(accountId, { addMode: V2NIMFriendAddMode.V2NIM_FRIEND_MODE_TYPE_APPLY, postscript: '' })
      if (this.current(epoch)) { await ChatCore.sdk.userService!.removeUserFromBlockList(accountId); this.onLoadBlocked() }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onSaveAlias(accountId: string, alias: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.friend(accountId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.friendService!.setFriendInfo(accountId, { alias: alias })
      if (this.current(epoch)) { this.onLoadContacts() }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onDeleteFriend(accountId: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.friend(accountId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.friendService!.deleteFriend(accountId, { deleteAlias: true })
      if (this.current(epoch)) { this.friendDeleted(accountId) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onSetBlocked(accountId: string, blocked: boolean): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!accountId || accountId === this.currentAccountId) { return false }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      if (blocked) { await ChatCore.sdk.userService!.addUserToBlockList(accountId) }
      else { await ChatCore.sdk.userService!.removeUserFromBlockList(accountId) }
      if (this.current(epoch)) { this.onLoadBlocked() }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onUpdateUser(params: V2NIMUserUpdateParams): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      const update: V2NIMUserUpdateParams = {}
      if (params.name !== undefined) { update.name = params.name }
      if (params.sign !== undefined) { update.sign = params.sign }
      if (params.avatar !== undefined) { update.avatar = params.avatar }
      if (params.mobile !== undefined) { update.mobile = params.mobile }
      if (params.email !== undefined) { update.email = params.email }
      if (params.birthday !== undefined) { update.birthday = params.birthday }
      if (params.gender !== undefined) { update.gender = params.gender }
      await ChatCore.sdk.userService!.updateSelfUserProfile(update)
      if (this.current(epoch)) { this.loadUserProfiles([this.currentAccountId], epoch, true) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onFriendApplication(application: V2NIMFriendAddApplication, accept: boolean): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (application.recipientAccountId !== this.currentAccountId || application.status !== V2NIMFriendAddApplicationStatus.V2NIM_FRIEND_ADD_APPLICATION_STATUS_INIT) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      if (accept) { await ChatCore.sdk.friendService!.acceptAddApplication(application) }
      else { await ChatCore.sdk.friendService!.rejectAddApplication(application, '') }
      if (this.current(epoch)) { this.onLoadApplications(); this.onLoadContacts() }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onTeamApplication(application: V2NIMTeamJoinActionInfo, accept: boolean): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (application.actionStatus !== V2NIMTeamJoinActionStatus.V2NIM_TEAM_JOIN_ACTION_STATUS_INIT) { return false }
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_APPLICATION && !this.manages(application.teamId)) { return this.deny() }
    if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_INVITATION && (application.targetAccountId ?? this.currentAccountId) !== this.currentAccountId) { return this.deny() }
    if (application.actionType !== V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_APPLICATION && application.actionType !== V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_INVITATION) { return false }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      if (application.actionType === V2NIMTeamJoinActionType.V2NIM_TEAM_JOIN_ACTION_TYPE_INVITATION) {
        if (accept) {
          const team = await ChatCore.sdk.teamService!.acceptInvitation(application)
          if (this.current(epoch)) { this.mergeTeams([team]); this.onLoadMembers(team.teamId) }
        } else { await ChatCore.sdk.teamService!.rejectInvitation(application, '') }
      } else if (accept) { await ChatCore.sdk.teamService!.acceptJoinApplication(application) }
      else { await ChatCore.sdk.teamService!.rejectJoinApplication(application, '') }
      if (this.current(epoch)) { this.onLoadApplications() }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onUpdateTeam(teamId: string, params: V2NIMUpdateTeamInfoParams): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    const changesRules = params.joinMode !== undefined || params.agreeMode !== undefined || params.inviteMode !== undefined ||
      params.updateInfoMode !== undefined || params.updateExtensionMode !== undefined || params.memberLimit !== undefined || params.serverExtension !== undefined
    const changesAvatar = params.avatar !== undefined
    if (changesAvatar ? !this.manages(teamId) : changesRules ? !this.manages(teamId) : !this.edits(teamId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.teamService!.updateTeamInfo(teamId, this.teamType(teamId), params)
      if (this.current(epoch)) {
        // SDK 本端保存不发群更新事件；头像保存完成前等待原生资料读回。
        if (params.avatar !== undefined) { await this.onLoadTeam(teamId) }
        else { this.onLoadTeam(teamId) }
      }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onInviteMembers(teamId: string, accountIds: string[]): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.invites(teamId) || accountIds.length === 0) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      const failed = await ChatCore.sdk.teamService!.inviteMember(teamId, this.teamType(teamId), accountIds, '')
      if (!this.current(epoch)) { return false }
      this.failedInviteeAccountIds = failed
      this.onLoadMembers(teamId)
      if (failed.length > 0) {
        promptAction.showToast({ message: $r('app.string.os_members_failed', failed.length.toString()) })
        return false
      }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onRemoveMember(teamId: string, accountId: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.managesMember(teamId, accountId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.teamService!.kickMember(teamId, this.teamType(teamId), [accountId])
      if (this.current(epoch)) { this.onLoadMembers(teamId) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onSaveTeamNick(teamId: string, nick: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.member(teamId, this.currentAccountId) || !nick.trim()) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.teamService!.updateSelfTeamMemberInfo(teamId, this.teamType(teamId), { teamNick: nick })
      if (this.current(epoch)) { this.onLoadMembers(teamId) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onSetManager(teamId: string, accountId: string, manager: boolean): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.owner(teamId) || !this.managesMember(teamId, accountId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.teamService!.updateTeamMemberRole(teamId, this.teamType(teamId), [accountId], manager ?
        V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER : V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_NORMAL)
      if (this.current(epoch)) { this.onLoadMembers(teamId) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onTransferTeam(teamId: string, accountId: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.owner(teamId) || accountId === this.currentAccountId || !this.member(teamId, accountId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.teamService!.transferTeamOwner(teamId, this.teamType(teamId), accountId, false)
      if (this.current(epoch)) { this.onLoadTeam(teamId); this.onLoadMembers(teamId) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onMuteTeam(teamId: string, muted: boolean): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.manages(teamId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.teamService!.setTeamChatBannedMode(teamId, this.teamType(teamId), muted ?
        V2NIMTeamChatBannedMode.V2NIM_TEAM_CHAT_BANNED_MODE_BANNED_NORMAL : V2NIMTeamChatBannedMode.V2NIM_TEAM_CHAT_BANNED_MODE_UNBAN)
      if (this.current(epoch)) { this.onLoadTeam(teamId) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onMuteMember(teamId: string, accountId: string, muted: boolean): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.managesMember(teamId, accountId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      await ChatCore.sdk.teamService!.setTeamMemberChatBannedStatus(teamId, this.teamType(teamId), accountId, muted)
      if (this.current(epoch)) { this.onLoadMembers(teamId) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onJoinTeam(teamId: string, postscript: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.team(teamId)?.isTeamEffective || this.team(teamId)?.joinMode === V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_INVITE) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      const team = await ChatCore.sdk.teamService!.applyJoinTeam(teamId, this.teamType(teamId), postscript)
      if (this.current(epoch) && team?.isValidTeam) { this.mergeTeams([team]); this.onLoadMembers(teamId) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onLeaveTeam(teamId: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.canLeaveTeam(teamId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      const team = this.team(teamId)
      if (osIsDiscussionTeam(team) && this.owner(teamId)) {
        // 沿旧讨论组退出：实时查成员，群主转让并退出，最后一人解散；失败时绝不猜测解散。
        let token = ''
        let successor: V2NIMTeamMember | undefined = undefined
        while (this.current(epoch)) {
          const page = await ChatCore.sdk.teamService!.getTeamMemberList(teamId, this.teamType(teamId), { limit: 100, nextToken: token })
          if (!this.current(epoch)) { return false }
          successor = page.memberList.find(member => member.inTeam && member.accountId !== this.currentAccountId)
          if (successor || page.finished) { break }
          if (!page.nextToken || page.nextToken === token) { throw new Error('Team member cursor did not advance') }
          token = page.nextToken
        }
        if (!this.current(epoch)) { return false }
        if (successor) { await ChatCore.sdk.teamService!.transferTeamOwner(teamId, this.teamType(teamId), successor.accountId, true) }
        else { await ChatCore.sdk.teamService!.dismissTeam(teamId, this.teamType(teamId)) }
      } else { await ChatCore.sdk.teamService!.leaveTeam(teamId, this.teamType(teamId)) }
      if (this.current(epoch) && team) { this.teamRemoved(team) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onDismissTeam(teamId: string): Promise<boolean> {
    if (!this.current(this.session)) { return false }
    if (!this.owner(teamId)) { return this.deny() }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    try {
      const team = this.team(teamId)
      await ChatCore.sdk.teamService!.dismissTeam(teamId, this.teamType(teamId))
      if (this.current(epoch) && team) { this.teamRemoved(team) }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally { this.endMutation(epoch) }
  }

  async onCreateTeam(params: V2NIMCreateTeamParams, accountIds: string[]): Promise<V2NIMTeam | undefined> {
    const epoch = this.beginMutation()
    if (epoch === undefined || !params.name.trim() || accountIds.length === 0) {
      if (epoch !== undefined) { this.endMutation(epoch) }
      return undefined
    }
    try {
      // 对齐旧高级群默认行为；每一项仍可由后续权限页通过 SDK 正式修改。
      if (params.joinMode === undefined) { params.joinMode = V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE }
      if (params.agreeMode === undefined) { params.agreeMode = V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_NO_AUTH }
      if (params.inviteMode === undefined) { params.inviteMode = V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_MANAGER }
      if (params.updateInfoMode === undefined) { params.updateInfoMode = V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER }
      if (params.updateExtensionMode === undefined) { params.updateExtensionMode = V2NIMTeamUpdateExtensionMode.V2NIM_TEAM_UPDATE_EXTENSION_MODE_MANAGER }
      // 讨论组由创建页按旧协议显式提供扩展及全员权限；高级群仍使用以上默认值。
      const result = await ChatCore.sdk.teamService!.createTeam(params, accountIds, '')
      if (!this.current(epoch)) { return undefined }
      this.mergeTeams([result.team])
      this.onLoadMembers(result.team.teamId)
      this.resetCreateTeamDraft()
      if (result.failedList.length > 0) { promptAction.showToast({ message: $r('app.string.os_members_failed', result.failedList.length.toString()) }) }
      else { this.success(epoch) }
      return result.team
    } catch (_) { this.error(epoch); return undefined }
    finally { this.endMutation(epoch) }
  }
  async onPickUserAvatar(context: common.Context | undefined): Promise<boolean> { return this.pickAvatar(context, undefined) }
  async onPickTeamAvatar(teamId: string, context: common.Context | undefined): Promise<boolean> {
    if (teamId && !this.manages(teamId)) { return this.deny() }
    return this.pickAvatar(context, teamId)
  }
  private async pickAvatar(context: common.Context | undefined, teamId: string | undefined): Promise<boolean> {
    if (!context) { return false }
    const epoch = this.beginMutation()
    if (epoch === undefined) { return false }
    const draftVersion = this.createDraftVersion
    let path = ''
    try {
      const options = new photoAccessHelper.PhotoSelectOptions()
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
      options.maxSelectNumber = 1
      const selection = await new photoAccessHelper.PhotoViewPicker().select(options)
      if (!this.current(epoch) || selection.photoUris.length === 0 || (teamId === '' && draftVersion !== this.createDraftVersion)) { return false }
      const extension = selection.photoUris[0].split('.').pop()?.toLowerCase() ?? 'jpg'
      const suffix = /^(jpg|jpeg|png|webp|gif|heic|bmp)$/.test(extension) ? extension : 'jpg'
      path = `${context.cacheDir}/novachat-avatar-${Date.now()}.${suffix}`
      const source = await fileIo.open(selection.photoUris[0], fileIo.OpenMode.READ_ONLY)
      try { await fileIo.copyFile(source.fd, path) } finally { await fileIo.close(source) }
      if (!this.current(epoch)) { return false }
      const task = ChatCore.sdk.storageService!.createUploadFileTask({ filePath: path, sceneName: 'nim_default_profile_icon' })
      if (!task) { throw new Error('Avatar upload task unavailable') }
      const url = await ChatCore.sdk.storageService!.uploadFile(task, (_progress: number) => {})
      if (!this.current(epoch) || (teamId === '' && draftVersion !== this.createDraftVersion)) { return false }
      if (teamId === undefined) {
        await ChatCore.sdk.userService!.updateSelfUserProfile({ avatar: url })
        if (this.current(epoch)) { this.loadUserProfiles([this.currentAccountId], epoch, true) }
      } else if (teamId) {
        if (!this.manages(teamId)) { return this.deny() }
        await ChatCore.sdk.teamService!.updateTeamInfo(teamId, this.teamType(teamId), { avatar: url })
        if (this.current(epoch)) { this.onLoadTeam(teamId) }
      } else { this.pendingTeamAvatar = url }
      if (!this.current(epoch)) { return false }
      this.success(epoch)
      return true
    } catch (_) { this.error(epoch); return false }
    finally {
      this.endMutation(epoch)
      if (path) { fileIo.unlink(path).catch(() => {}) }
    }
  }

  resetCreateTeamDraft(): void { this.pendingTeamAvatar = ''; this.createDraftVersion++ }

  sharedCount(conversationId: string, messageType: V2NIMMessageType): number | undefined {
    if (!this.sharedQueryComplete.has(conversationId) || this.sharedLoading.has(conversationId) || this.sharedFailed.has(conversationId)) { return undefined }
    const messages = this.sharedMessages.get(conversationId)
    return messages?.filter(message => message.messageType === messageType).length
  }

  @Computed get friendIndex(): Map<string, V2NIMFriend> {
    const index = new Map<string, V2NIMFriend>()
    this.friends.forEach(friend => index.set(friend.accountId, friend))
    return index
  }
  @Computed get userIndex(): Map<string, V2NIMUser> {
    const index = new Map<string, V2NIMUser>()
    this.friends.forEach(friend => { if (friend.userProfile) { index.set(friend.accountId, friend.userProfile) } })
    this.users.forEach(user => index.set(user.accountId, user))
    return index
  }
  friend(accountId: string): V2NIMFriend | undefined { return this.friendIndex.get(accountId) }
  user(accountId: string): V2NIMUser | undefined { return this.userIndex.get(accountId) }
  name(accountId: string, teamId: string = ''): string {
    return osDisplayName(accountId, this.user(accountId), this.friend(accountId), teamId ? this.member(teamId, accountId) : undefined,
      accountId === this.currentAccountId)
  }
  avatarName(accountId: string): string { return osAvatarName(accountId, this.user(accountId), this.friend(accountId)) }
  avatar(accountId: string): string { return osDisplayAvatar(this.user(accountId), this.friend(accountId)) }
  /** 仅投影一次排序所需的名称；比较器不再查找实体，也不复制实体字段到 DTO。 */
  sortedFriends(search: string): V2NIMFriend[] {
    const users = new Map<string, V2NIMUser>()
    this.users.forEach(user => users.set(user.accountId, user))
    const names = new Map<string, string>()
    const sections = new Map<string, string>()
    const result = this.friends.filter(friend => {
      const match = osPersonSearch(friend.accountId, search, users.get(friend.accountId), friend, undefined,
        friend.accountId === this.currentAccountId)
      const name = match.primaryText
      names.set(friend.accountId, name)
      const first = name.charAt(0).toUpperCase()
      sections.set(friend.accountId, /^[A-Z]$/.test(first) ? first : '#')
      return match.matches
    })
    return result.sort((left, right) => {
      const leftSection = sections.get(left.accountId) ?? '#'
      const rightSection = sections.get(right.accountId) ?? '#'
      if (leftSection === rightSection) { return (names.get(left.accountId) ?? '').localeCompare(names.get(right.accountId) ?? '') }
      if (leftSection === '#') { return 1 }
      if (rightSection === '#') { return -1 }
      return leftSection.localeCompare(rightSection)
    })
  }
  team(teamId: string): V2NIMTeam | undefined { return this.teams.find(item => item.teamId === teamId) }
  member(teamId: string, accountId: string): V2NIMTeamMember | undefined {
    return this.members.find(item => item.teamId === teamId && item.accountId === accountId && item.inTeam)
  }
  canLeaveTeam(teamId: string): boolean {
    const role = this.member(teamId, this.currentAccountId)?.memberRole
    return role === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_NORMAL || role === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER ||
      (role === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER && osIsDiscussionTeam(this.team(teamId)))
  }
  owner(teamId: string): boolean {
    return this.member(teamId, this.currentAccountId)?.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER
  }
  manages(teamId: string): boolean {
    const role = this.member(teamId, this.currentAccountId)?.memberRole
    return role === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER ||
      role === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER
  }
  edits(teamId: string): boolean {
    return this.member(teamId, this.currentAccountId) !== undefined && (this.manages(teamId) ||
      this.team(teamId)?.updateInfoMode === V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL)
  }
  invites(teamId: string): boolean {
    return this.member(teamId, this.currentAccountId) !== undefined && (this.manages(teamId) ||
      this.team(teamId)?.inviteMode === V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL)
  }
  managesMember(teamId: string, accountId: string): boolean {
    const member = this.member(teamId, accountId)
    return member !== undefined && accountId !== this.currentAccountId &&
      member.memberRole !== V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER &&
      (this.owner(teamId) || (this.manages(teamId) &&
        member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_NORMAL))
  }
}
