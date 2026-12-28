import {
  V2NIMMessage, V2NIMMessagePin, V2NIMMessagePinNotification, V2NIMMessagePinState,
  V2NIMMessageDeletedNotification, V2NIMMessageRevokeNotification, V2NIMClearHistoryNotification,
  V2NIMUser, V2NIMFriend, V2NIMTeamMember, V2NIMTeamType, V2NIMConversationType,
  V2NIMLoginStatus, V2NIMError, V2NIMErrorCode
} from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { ChatSession } from './ChatSession'
import { MessageModel } from '../model/MessageModel'

interface PinLocalExtension { isServerAntispam?: boolean; revoke_message_local?: boolean }

/** 只管理当前聊天页的Pin；SDK实体保留原引用，不缓存SDK或Service。 */
@ObservedV2
export class MessagePins {
  @Trace items: V2NIMMessagePin[] = []
  @Trace messages: MessageModel[] = []
  @Trace users: V2NIMUser[] = []
  @Trace friends: V2NIMFriend[] = []
  @Trace members: V2NIMTeamMember[] = []
  @Trace busyIds: string[] = []
  private session?: ChatSession
  private accountId: string = ''
  private active: boolean = false
  private generation: number = 0
  private query: number = 0
  private loading: boolean = false
  private userRevision: number = 0
  private friendRevision: number = 0
  private memberRevision: number = 0
  private changes: V2NIMMessagePinNotification[] = []
  private unavailable: Set<string> = new Set<string>()
  private pinChanged: (item: V2NIMMessagePinNotification) => void = () => {}
  private deleted: (items: V2NIMMessageDeletedNotification[]) => void = () => {}
  private revoked: (items: V2NIMMessageRevokeNotification[]) => void = () => {}
  private cleared: (items: V2NIMClearHistoryNotification[]) => void = () => {}
  private loginChanged: (status: V2NIMLoginStatus) => void = () => {}
  private usersChanged: (users: V2NIMUser[]) => void = () => {}
  private friendChanged: (friend: V2NIMFriend) => void = () => {}
  private friendDeleted: (id: string) => void = () => {}
  private membersChanged: (members: V2NIMTeamMember[]) => void = () => {}
  private membersLeft: (members: V2NIMTeamMember[]) => void = () => {}
  private membersKicked: (operatorId: string, members: V2NIMTeamMember[]) => void = () => {}

  async show(session: ChatSession): Promise<void> {
    this.hide()
    const account = ChatCore.sdk.loginService.getLoginUser()
    if (this.session !== session || this.accountId !== account) {
      this.reset(); this.unavailable.clear()
    }
    this.session = session; this.accountId = account
    // 隐藏期间可能在聊天页删除/撤回消息；重新显示时重新校验列表正文。
    this.messages = []
    if (!account || !session.conversationId) { return }
    this.active = true
    const generation = this.generation
    this.pinChanged = (item: V2NIMMessagePinNotification): void => {
      if (!this.alive(generation) || item.pin.messageRefer.conversationId !== session.conversationId) { return }
      if (this.loading) { this.changes.push(item) }
      this.apply(item)
      this.hydrate(generation).catch(() => {})
    }
    this.deleted = (items: V2NIMMessageDeletedNotification[]): void => {
      if (this.alive(generation)) { items.forEach((item: V2NIMMessageDeletedNotification): void => this.removeUnavailable(item.messageRefer.conversationId, item.messageRefer.messageClientId)) }
    }
    this.revoked = (items: V2NIMMessageRevokeNotification[]): void => {
      if (this.alive(generation)) { items.forEach((item: V2NIMMessageRevokeNotification): void => this.removeUnavailable(item.messageRefer.conversationId, item.messageRefer.messageClientId)) }
    }
    this.cleared = (items: V2NIMClearHistoryNotification[]): void => {
      if (!this.alive(generation) || !items.some((item: V2NIMClearHistoryNotification): boolean => item.conversationId === session.conversationId)) { return }
      this.query++; this.loading = false; this.items = []; this.messages = []
    }
    this.loginChanged = (status: V2NIMLoginStatus): void => {
      if (status === V2NIMLoginStatus.V2NIM_LOGIN_STATUS_LOGOUT) { this.hide(); this.reset() }
      else if (this.alive(generation) && status === V2NIMLoginStatus.V2NIM_LOGIN_STATUS_LOGINED) { this.refresh().catch(() => {}) }
    }
    this.usersChanged = (users: V2NIMUser[]): void => {
      if (this.alive(generation)) { this.userRevision++; this.users = this.users.filter((old: V2NIMUser): boolean => !users.some((item: V2NIMUser): boolean => item.accountId === old.accountId)).concat(users) }
    }
    this.friendChanged = (friend: V2NIMFriend): void => {
      if (this.alive(generation)) { this.friendRevision++; this.friends = this.friends.filter((item: V2NIMFriend): boolean => item.accountId !== friend.accountId).concat(friend) }
    }
    this.friendDeleted = (id: string): void => { if (this.alive(generation)) { this.friendRevision++; this.friends = this.friends.filter((item: V2NIMFriend): boolean => item.accountId !== id) } }
    this.membersChanged = (members: V2NIMTeamMember[]): void => { if (this.alive(generation)) { this.memberEvents(members, false) } }
    this.membersLeft = (members: V2NIMTeamMember[]): void => { if (this.alive(generation)) { this.memberEvents(members, true) } }
    this.membersKicked = (_operatorId: string, members: V2NIMTeamMember[]): void => { if (this.alive(generation)) { this.memberEvents(members, true) } }
    ChatCore.sdk.messageService!.on('onMessagePinNotification', this.pinChanged)
    ChatCore.sdk.messageService!.on('onMessageDeletedNotifications', this.deleted)
    ChatCore.sdk.messageService!.on('onMessageRevokeNotifications', this.revoked)
    ChatCore.sdk.messageService!.on('onClearHistoryNotifications', this.cleared)
    ChatCore.sdk.loginService.on('onLoginStatus', this.loginChanged)
    ChatCore.sdk.userService!.on('onUserProfileChanged', this.usersChanged)
    ChatCore.sdk.friendService!.on('onFriendInfoChanged', this.friendChanged)
    ChatCore.sdk.friendService!.on('onFriendDeleted', this.friendDeleted)
    if (session.isGroup) {
      ChatCore.sdk.teamService!.on('onTeamMemberInfoUpdated', this.membersChanged)
      ChatCore.sdk.teamService!.on('onTeamMemberJoined', this.membersChanged)
      ChatCore.sdk.teamService!.on('onTeamMemberLeft', this.membersLeft)
      ChatCore.sdk.teamService!.on('onTeamMemberKicked', this.membersKicked)
    }
    await this.refresh()
  }

  hide(): void {
    this.generation++; this.query++
    if (this.active) {
      ChatCore.sdk.messageService!.off('onMessagePinNotification', this.pinChanged)
      ChatCore.sdk.messageService!.off('onMessageDeletedNotifications', this.deleted)
      ChatCore.sdk.messageService!.off('onMessageRevokeNotifications', this.revoked)
      ChatCore.sdk.messageService!.off('onClearHistoryNotifications', this.cleared)
      ChatCore.sdk.loginService.off('onLoginStatus', this.loginChanged)
      ChatCore.sdk.userService!.off('onUserProfileChanged', this.usersChanged)
      ChatCore.sdk.friendService!.off('onFriendInfoChanged', this.friendChanged)
      ChatCore.sdk.friendService!.off('onFriendDeleted', this.friendDeleted)
      if (this.session?.isGroup) {
        ChatCore.sdk.teamService!.off('onTeamMemberInfoUpdated', this.membersChanged)
        ChatCore.sdk.teamService!.off('onTeamMemberJoined', this.membersChanged)
        ChatCore.sdk.teamService!.off('onTeamMemberLeft', this.membersLeft)
        ChatCore.sdk.teamService!.off('onTeamMemberKicked', this.membersKicked)
      }
    }
    this.active = false; this.loading = false; this.changes = []; this.busyIds = []; this.members = []
  }

  async refresh(): Promise<void> {
    if (!this.alive(this.generation) || !this.session) { return }
    const generation = this.generation, query = ++this.query
    this.loading = true; this.changes = []
    try {
      const items = await ChatCore.sdk.messageService!.getPinnedMessageList(this.session.conversationId)
      if (!this.alive(generation) || query !== this.query) { return }
      this.items = items.filter((item: V2NIMMessagePin): boolean => item.messageRefer.conversationId === this.session?.conversationId && !this.unavailable.has(item.messageRefer.messageClientId))
      this.changes.forEach((item: V2NIMMessagePinNotification): void => this.apply(item))
      this.sort()
      await this.hydrate(generation)
    } finally {
      if (this.alive(generation) && query === this.query) { this.loading = false; this.changes = [] }
    }
  }

  modelFor(pin: V2NIMMessagePin): MessageModel | undefined {
    if (pin.messageRefer.conversationId !== this.session?.conversationId) { return undefined }
    const id = pin.messageRefer.messageClientId
    const model = this.session?.find(id) ?? this.messages.find((item: MessageModel): boolean => item.message.messageClientId === id)
    return !model || model.recalled || this.blockedContent(model.message.localExtension) ? undefined : model
  }
  canUnpin(pin: V2NIMMessagePin): boolean {
    return this.alive(this.generation) && !!this.session && !this.session.blocked &&
      (!this.session.isGroup || (!!this.session.mineMember?.inTeam && this.session.team?.isValidTeam !== false)) &&
      pin.messageRefer.conversationId === this.session.conversationId &&
      this.items.some((item: V2NIMMessagePin): boolean => item.messageRefer.messageClientId === pin.messageRefer.messageClientId) &&
      !this.busyIds.includes(pin.messageRefer.messageClientId)
  }
  /** 无法回读正文的历史Pin仍允许用SDK原始refer取消。 */
  async unpin(pin: V2NIMMessagePin): Promise<boolean> {
    if (!this.canUnpin(pin)) { return false }
    const generation = this.generation, id = pin.messageRefer.messageClientId
    this.busyIds = this.busyIds.concat(id)
    try {
      await ChatCore.sdk.messageService!.unpinMessage(pin.messageRefer)
      return this.alive(generation)
    } catch (error) {
      if (this.alive(generation) && (error as V2NIMError).code === V2NIMErrorCode.V2NIM_ERROR_CODE_PIN_NOT_EXIST) {
        try { await this.refresh(); return this.alive(generation) } catch (_) { return false }
      }
      return false
    } finally { if (this.alive(generation)) { this.busyIds = this.busyIds.filter((item: string): boolean => item !== id) } }
  }

  isPinned(model: MessageModel): boolean {
    return !model.recalled && model.message.conversationId === this.session?.conversationId &&
      this.items.some((item: V2NIMMessagePin): boolean => item.messageRefer.messageClientId === model.message.messageClientId)
  }
  operatorName(model: MessageModel): string {
    const id = this.items.find((item: V2NIMMessagePin): boolean => item.messageRefer.messageClientId === model.message.messageClientId)?.operatorId ?? ''
    const user = this.users.find((item: V2NIMUser): boolean => item.accountId === id)
    const friend = this.friends.find((item: V2NIMFriend): boolean => item.accountId === id)
    const member = this.members.find((item: V2NIMTeamMember): boolean => item.accountId === id) ??
      (model.message.senderId === id ? model.senderMember : undefined)
    return (friend?.alias?.trim() || '') || (member?.teamNick?.trim() || '') ||
      ((user ?? friend?.userProfile)?.name?.trim() || '') || id
  }
  canToggle(model: MessageModel): boolean {
    const message = model.message, code = message.messageStatus?.errorCode
    return this.alive(this.generation) && !!this.session && !this.session.blocked &&
      (!this.session.isGroup || (!!this.session.mineMember?.inTeam && this.session.team?.isValidTeam !== false)) &&
      message.conversationId === this.session.conversationId && !model.recalled && message.sendingState === 1 &&
      !this.blockedContent(message.localExtension) && (code === undefined || code === 200) && !this.busyIds.includes(message.messageClientId) &&
      ([0, 1, 2, 3, 4, 6].includes(message.messageType) || (message.messageType === 100 && [101, 102].includes(model.customType)))
  }
  async toggle(model: MessageModel): Promise<boolean> {
    if (!this.canToggle(model)) { return false }
    const generation = this.generation, id = model.message.messageClientId
    const existing = this.items.find((item: V2NIMMessagePin): boolean => item.messageRefer.messageClientId === id)
    if (existing) { return this.unpin(existing) }
    this.busyIds = this.busyIds.concat(id)
    try {
      await ChatCore.sdk.messageService!.pinMessage(model.message)
      return this.alive(generation)
    } catch (error) {
      const code = (error as V2NIMError).code
      if (this.alive(generation) && code === V2NIMErrorCode.V2NIM_ERROR_CODE_PIN_ALREADY_EXIST) {
        try { await this.refresh(); return this.alive(generation) } catch (_) { return false }
      }
      return false
    } finally { if (this.alive(generation)) { this.busyIds = this.busyIds.filter((item: string): boolean => item !== id) } }
  }

  private alive(generation: number): boolean {
    return this.active && generation === this.generation && this.accountId === ChatCore.sdk.loginService.getLoginUser()
  }
  private reset(): void { this.items = []; this.messages = []; this.users = []; this.friends = []; this.members = [] }
  private memberEvents(members: V2NIMTeamMember[], removed: boolean): void {
    if (!this.session?.isGroup) { return }
    const target = ChatCore.sdk.conversationIdUtil.parseConversationTargetId(this.session.conversationId)
    const relevant = members.filter((member: V2NIMTeamMember): boolean => member.teamId === target)
    if (relevant.length === 0) { return }
    this.memberRevision++
    this.members = this.members.filter((old: V2NIMTeamMember): boolean =>
      !relevant.some((member: V2NIMTeamMember): boolean => member.accountId === old.accountId))
    if (!removed) { this.members = this.members.concat(relevant) }
  }
  private blockedContent(extension?: string): boolean {
    if (!extension) { return false }
    try { const value = JSON.parse(extension) as PinLocalExtension; return !!value.isServerAntispam || !!value.revoke_message_local }
    catch (_) { return false }
  }
  private sort(): void { this.items = this.items.slice().sort((a: V2NIMMessagePin, b: V2NIMMessagePin): number => (b.createTime ?? 0) - (a.createTime ?? 0)) }
  private apply(item: V2NIMMessagePinNotification): void {
    const id = item.pin.messageRefer.messageClientId
    this.items = this.items.filter((pin: V2NIMMessagePin): boolean => pin.messageRefer.messageClientId !== id)
    if (item.pinState !== V2NIMMessagePinState.V2NIM_MESSAGE_PIN_STATE_NOT_PINNED && !this.unavailable.has(id)) { this.items = this.items.concat(item.pin) }
    this.sort()
  }
  private removeUnavailable(conversationId: string, id: string): void {
    if (conversationId !== this.session?.conversationId) { return }
    this.unavailable.add(id)
    this.items = this.items.filter((item: V2NIMMessagePin): boolean => item.messageRefer.messageClientId !== id)
  }
  private async hydrate(generation: number): Promise<void> {
    const missing = this.items.filter((item: V2NIMMessagePin): boolean => !this.session?.find(item.messageRefer.messageClientId) &&
      !this.messages.some((model: MessageModel): boolean => model.message.messageClientId === item.messageRefer.messageClientId))
    if (missing.length > 0) {
      try {
        const messages = await ChatCore.sdk.messageService!.getMessageListByRefers(missing.map((item: V2NIMMessagePin) => item.messageRefer))
        if (!this.alive(generation)) { return }
        this.messages = this.messages.filter((model: MessageModel): boolean => !messages.some((message: V2NIMMessage): boolean => message.messageClientId === model.message.messageClientId))
          .concat(messages.map((message: V2NIMMessage): MessageModel => new MessageModel(message)))
      } catch (_) {} // 正文失败仍读取身份资料，列表保留不可用提示及取消Pin。
    }
    // 历史 Pin 的独立模型没有聊天页的资料回填；只补缺失发送者，保留原模型及 SDK 引用。
    const senderIds = this.items.filter((item: V2NIMMessagePin): boolean => {
      const model = this.modelFor(item)
      return !model?.sender || !model?.senderFriend
    }).map((item: V2NIMMessagePin): string => this.modelFor(item)?.message.senderId ?? item.messageRefer.senderId)
    const ids = Array.from(new Set(this.items.map((item: V2NIMMessagePin): string => item.operatorId).concat(senderIds)))
      .filter((id: string): boolean => !!id)
    if (ids.length === 0 || !this.alive(generation)) { return }
    const userRevision = this.userRevision
    try {
      const users = await ChatCore.sdk.userService!.getUserList(ids)
      if (!this.alive(generation)) { return }
      if (userRevision === this.userRevision) { this.usersChanged(users) }
    } catch (_) {} // 用户资料失败可继续使用好友备注或账号。
    if (!this.alive(generation)) { return }
    const friendRevision = this.friendRevision
    try {
      const friends = await ChatCore.sdk.friendService!.getFriendByIds(ids)
      if (!this.alive(generation)) { return }
      if (friendRevision === this.friendRevision) { friends.forEach((friend: V2NIMFriend): void => this.friendChanged(friend)) }
    } catch (_) {}
    if (!this.alive(generation) || !this.session?.isGroup) { return }
    const target = ChatCore.sdk.conversationIdUtil.parseConversationTargetId(this.session.conversationId)
    const type = ChatCore.sdk.conversationIdUtil.parseConversationType(this.session.conversationId) ===
      V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM ? V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER : V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL
    const knownOperator = (id: string): boolean => this.members.some((member: V2NIMTeamMember): boolean => member.accountId === id) ||
      this.items.some((pin: V2NIMMessagePin): boolean =>
        (this.modelFor(pin)?.message.senderId ?? pin.messageRefer.senderId) === id && !!this.modelFor(pin)?.senderMember)
    const operatorIds = this.items.map((pin: V2NIMMessagePin): string => pin.operatorId)
      .filter((id: string): boolean => !!id && !knownOperator(id))
    const memberIds = Array.from(new Set(this.items.filter((pin: V2NIMMessagePin): boolean => !this.modelFor(pin)?.senderMember)
      .map((pin: V2NIMMessagePin): string => this.modelFor(pin)?.message.senderId ?? pin.messageRefer.senderId).concat(operatorIds)))
      .filter((id: string): boolean => !!id)
    const memberRevision = this.memberRevision
    for (let offset = 0; offset < memberIds.length; offset += 100) {
      const batch = memberIds.slice(offset, offset + 100)
      try {
        const members = await ChatCore.sdk.teamService!.getTeamMemberListByIds(target, type, batch)
        if (!this.alive(generation)) { return }
        if (memberRevision === this.memberRevision) {
          this.members = this.members.filter((member: V2NIMTeamMember): boolean => !batch.includes(member.accountId))
            .concat(members.filter((member: V2NIMTeamMember): boolean => member.teamId === target && batch.includes(member.accountId)))
        }
      } catch (_) {} // 离群、成员不可读时按 Core 身份规则回退，不阻断 Pin 正文。
    }
  }
}
