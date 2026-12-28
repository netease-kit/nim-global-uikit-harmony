import { common } from '@kit.AbilityKit'
import { sceneMap } from '@kit.MapKit'
import { preferences } from '@kit.ArkData'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import {
  V2NIMMessage, V2NIMMessageRefer, V2NIMConversation, V2NIMLocalConversation, V2NIMFriend, V2NIMCollection, V2NIMUser,
  V2NIMMessageType, V2NIMMessageSendingState, V2NIMConversationType, V2NIMMessageQuickComment,
  V2NIMMessageRevokeNotification, V2NIMMessageDeletedNotification, V2NIMMessageQuickCommentNotification,
  V2NIMP2PMessageReadReceipt, V2NIMTeamMessageReadReceipt, V2NIMCustomNotification, V2NIMQueryDirection,
  V2NIMMessageSearchExParams, V2NIMMessageSearchItem, V2NIMMessageSearchType, V2NIMFriendAddMode,
  V2NIMTeamType, V2NIMTeam, V2NIMTeamMember, V2NIMUserStatus, V2NIMLoginStatus, V2NIMSendMessageParams,
  V2NIMMessagePushConfig, V2NIMClearHistoryNotification
} from '@nimsdk/base'
import { ChatSession, ComposerPanel, ForwardMode } from './ChatSession'
import { ForwardAttempt } from './ForwardAttempt'
import { MessageModel } from '../model/MessageModel'
import { canReply, canSave, canRecall, canForward, canMergeForward, canReact } from '../logic/MessagePolicy'
import { timelineContains } from '../logic/MessageBehavior'
import { replyReference } from '../logic/ReplyReference'
import { MentionRange } from '../logic/MentionRanges'
import { RequestEpoch, CommentChange, applyCommentChange, mergeCommentQuery, mentionExtension } from '../logic/MessageSdkRules'
import { MergeFiles } from '../custom/MergeFiles'
import { buildMessagePushPayload } from '../logic/MessagePushPayload'
import { CustomMessageExtension } from '../custom/CustomMessageExtension'

export type MessageConversation = V2NIMConversation | V2NIMLocalConversation
export interface MessagePlatformHooks {
  chooseMedia?: (session: ChatSession) => Promise<boolean>
  captureMedia?: (session: ChatSession) => Promise<boolean>
  chooseImage?: (session: ChatSession) => Promise<boolean>
  chooseVideo?: (session: ChatSession) => Promise<boolean>
  chooseFile?: (session: ChatSession) => Promise<boolean>
  chooseLocation?: (session: ChatSession) => Promise<boolean>
  takePhoto?: (session: ChatSession) => Promise<boolean>
  takeVideo?: (session: ChatSession) => Promise<boolean>
  startRecording?: (session: ChatSession) => Promise<boolean>
  finishRecording?: (session: ChatSession, cancel: boolean) => Promise<boolean>
  playAudio?: (model: MessageModel) => Promise<void>
  openFile?: (model: MessageModel) => Promise<void>
  shareFile?: (model: MessageModel) => Promise<void>
  ensureLocalMedia?: (model: MessageModel) => Promise<string>
  requestWaveform?: (model: MessageModel) => (() => void)
  stopAudio?: () => Promise<void>
  dispose?: () => Promise<void>
  openLocation?: (model: MessageModel) => Promise<void>
  openLink?: (url: string) => Promise<void>
  saveMedia?: (model: MessageModel) => Promise<boolean>
}
interface SavedPayload { message: string; conversationName?: string; senderName?: string; avatar?: string }
interface TypingPayload { typing?: number }
interface RevokePayload { revoke_message_local?: boolean; revoke_message_client_id?: string; originalText?: string }
interface LocalSearchPage { messages: V2NIMMessage[]; nextPageToken: string; hasMore: boolean }

@ObservedV2
export class SavedMessage {
  @Trace collection: V2NIMCollection
  @Trace message?: MessageModel
  constructor(collection: V2NIMCollection) { this.collection = collection }
}

/** SDK实体和页面状态由本模块直接管理；不缓存SDK或Service。 */
@ObservedV2
export class MessageState {
  private static sharedInstance?: MessageState
  static get shared(): MessageState {
    if (!MessageState.sharedInstance) { MessageState.sharedInstance = new MessageState() }
    return MessageState.sharedInstance
  }
  @Trace sdkReady: boolean = false
  @Trace accountId: string = ''
  @Trace revision: number = 0
  @Trace conversations: MessageConversation[] = []
  @Trace friends: V2NIMFriend[] = []
  @Trace targetLoading: boolean = false
  @Trace targetFailed: boolean = false
  @Trace saved: SavedMessage[] = []
  @Trace savedLoading: boolean = false
  @Trace savedFailed: boolean = false
  @Trace recallWindow: number = 120000
  /** 交付配置，沿旧版同一pushConfig结构；不开放用户编辑页。 */
  pushConfig: V2NIMMessagePushConfig = {}
  platform: MessagePlatformHooks = {}
  private context?: common.Context
  private gateVersions: Map<string, number> = new Map<string, number>()
  private sessions: Map<string, ChatSession> = new Map<string, ChatSession>()
  private users: Map<string, V2NIMUser> = new Map<string, V2NIMUser>()
  private senderMembers: Map<string, V2NIMTeamMember> = new Map<string, V2NIMTeamMember>()
  private recallWrites: Map<string, Promise<V2NIMMessage | undefined>> = new Map<string, Promise<V2NIMMessage | undefined>>()
  private recalledSources: Set<string> = new Set<string>()
  private userIdentityRevision: number = 0
  private userIdentityVersions: Map<string, number> = new Map<string, number>()
  private friendIdentityRevision: number = 0
  private friendIdentityVersions: Map<string, number> = new Map<string, number>()
  private memberIdentityRevision: number = 0
  private requests: RequestEpoch = new RequestEpoch()
  private receiptRequests: RequestEpoch = new RequestEpoch()
  private lifetime: number = 0
  private visible: Set<string> = new Set<string>()
  private historyAnchors: Map<string, V2NIMMessage> = new Map<string, V2NIMMessage>()
  private commentChanges: Map<string, CommentChange<V2NIMMessageQuickComment>[]> = new Map<string, CommentChange<V2NIMMessageQuickComment>[]>()
  private pendingReactions: Set<string> = new Set<string>()
  private remoteTypingTimers: Map<string, number> = new Map<string, number>()
  private localTypingTimers: Map<string, number> = new Map<string, number>()
  private lastTyping: Map<string, number> = new Map<string, number>()
  private receiveMessages: (messages: V2NIMMessage[]) => void = () => {}
  private modifiedMessages: (messages: V2NIMMessage[]) => void = () => {}
  private sendChanged: (message: V2NIMMessage) => void = () => {}
  private revokedMessages: (items: V2NIMMessageRevokeNotification[]) => void = () => {}
  private deletedMessages: (items: V2NIMMessageDeletedNotification[]) => void = () => {}
  private clearedMessages: (items: V2NIMClearHistoryNotification[]) => void = () => {}
  private quickCommentChanged: (item: V2NIMMessageQuickCommentNotification) => void = () => {}
  private p2pReceiptChanged: (items: V2NIMP2PMessageReadReceipt[]) => void = () => {}
  private teamReceiptChanged: (items: V2NIMTeamMessageReadReceipt[]) => void = () => {}
  private customNotifications: (items: V2NIMCustomNotification[]) => void = () => {}
  private friendChanged: (friend: V2NIMFriend) => void = () => {}
  private friendDeleted: (accountId: string) => void = () => {}
  private userChanged: (users: V2NIMUser[]) => void = () => {}
  private blockAdded: (user: V2NIMUser) => void = () => {}
  private blockRemoved: (accountId: string) => void = () => {}
  private presenceChanged: (statuses: V2NIMUserStatus[]) => void = () => {}
  private teamChanged: (team: V2NIMTeam) => void = () => {}
  private teamRemoved: (team: V2NIMTeam) => void = () => {}
  private membersChanged: (members: V2NIMTeamMember[]) => void = () => {}
  private membersRemoved: (members: V2NIMTeamMember[]) => void = () => {}
  private membersKicked: (operator: string, members: V2NIMTeamMember[]) => void = () => {}
  private loginChanged: (status: V2NIMLoginStatus) => void = () => {}

  private attachSdk(context?: common.Context): void {
    if (context) {
      this.context = context
      // 即使SDK已连接也清理旧草稿；清理失败不影响聊天，新版本不再读取它。
      try { preferences.deletePreferences(context, { name: 'novachat_message_drafts' }).catch(() => {}) } catch (_) {}
    }
    const account = ChatCore.sdk.loginService.getLoginUser()
    if (this.sdkReady && this.accountId === account) { return }
    this.detachSdk()
    if (!account) { return }
    this.accountId = account; this.sdkReady = true
    const generation = this.lifetime
    this.receiveMessages = (messages: V2NIMMessage[]): void => { if (this.alive(generation)) { this.receive(messages) } }
    this.modifiedMessages = (messages: V2NIMMessage[]): void => { if (this.alive(generation)) { this.ingest(messages) } }
    this.sendChanged = (message: V2NIMMessage): void => { if (this.alive(generation)) { this.ingest([message]) } }
    this.revokedMessages = (items: V2NIMMessageRevokeNotification[]): void => { if (this.alive(generation)) { this.revokeEvents(items) } }
    this.deletedMessages = (items: V2NIMMessageDeletedNotification[]): void => { if (this.alive(generation)) { this.deleteEvents(items) } }
    this.clearedMessages = (items: V2NIMClearHistoryNotification[]): void => {
      if (this.alive(generation)) { items.forEach((item: V2NIMClearHistoryNotification): void => { const session = this.sessions.get(item.conversationId); if (session) { session.messages = []; session.media = []; session.files = []; session.searchResults = []; session.hasMore = false } }) }
    }
    this.quickCommentChanged = (item: V2NIMMessageQuickCommentNotification): void => { if (this.alive(generation)) { this.commentEvent(item) } }
    this.p2pReceiptChanged = (items: V2NIMP2PMessageReadReceipt[]): void => { if (this.alive(generation)) { items.forEach((item: V2NIMP2PMessageReadReceipt): void => this.applyP2PReceipt(item)) } }
    this.teamReceiptChanged = (items: V2NIMTeamMessageReadReceipt[]): void => { if (this.alive(generation)) { items.forEach((item: V2NIMTeamMessageReadReceipt): void => { this.receiptRequests.invalidate(item.messageClientId); const model = this.sessions.get(item.conversationId)?.find(item.messageClientId); if (model) { model.receipt = item } }) } }
    this.customNotifications = (items: V2NIMCustomNotification[]): void => { if (this.alive(generation)) { this.receiveTyping(items) } }
    this.friendChanged = (friend: V2NIMFriend): void => { if (this.alive(generation)) { this.updateFriend(friend) } }
    this.friendDeleted = (id: string): void => { if (this.alive(generation)) { this.friendLost(id) } }
    this.userChanged = (users: V2NIMUser[]): void => { if (this.alive(generation)) { this.applyUsers(users) } }
    this.blockAdded = (user: V2NIMUser): void => {
      if (!this.alive(generation)) { return }
      this.sessions.forEach((session: ChatSession): void => {
        if (!session.isGroup && this.target(session) === user.accountId) {
          this.gateVersions.set(session.conversationId, (this.gateVersions.get(session.conversationId) ?? 0) + 1)
          session.blocked = true; session.isFriend = false; session.inputAllowed = false
          session.panel = ComposerPanel.None; session.closeMenu(); this.finishRecording(session, true).catch(() => {})
        }
      })
    }
    this.blockRemoved = (id: string): void => {
      if (!this.alive(generation)) { return }
      this.sessions.forEach((session: ChatSession): void => {
        if (!session.isGroup && this.target(session) === id) {
          this.gateVersions.set(session.conversationId, (this.gateVersions.get(session.conversationId) ?? 0) + 1)
          this.refreshGate(session).catch(() => { session.inputAllowed = false })
        }
      })
    }
    this.presenceChanged = (statuses: V2NIMUserStatus[]): void => { if (this.alive(generation)) { statuses.forEach((status: V2NIMUserStatus): void => { this.sessions.forEach((session: ChatSession): void => { if (!session.isGroup && this.target(session) === status.accountId) { session.online = status.statusType === 1 } }) }) } }
    this.teamChanged = (team: V2NIMTeam): void => { if (this.alive(generation)) { this.sessions.forEach((session: ChatSession): void => { if (session.isGroup && this.target(session) === team.teamId) { session.team = team; session.memberCount = team.memberCount; this.groupGate(session) } }) } }
    this.teamRemoved = (team: V2NIMTeam): void => { if (this.alive(generation)) { this.sessions.forEach((session: ChatSession): void => { if (session.isGroup && this.target(session) === team.teamId) { this.gateVersions.set(session.conversationId, (this.gateVersions.get(session.conversationId) ?? 0) + 1); session.mineMember = undefined; session.inputAllowed = false; session.panel = ComposerPanel.None } }) } }
    this.membersChanged = (members: V2NIMTeamMember[]): void => { if (this.alive(generation)) { this.memberEvents(members, false) } }
    this.membersRemoved = (members: V2NIMTeamMember[]): void => { if (this.alive(generation)) { this.memberEvents(members, true) } }
    this.membersKicked = (_operator: string, members: V2NIMTeamMember[]): void => { if (this.alive(generation)) { this.memberEvents(members, true) } }
    this.loginChanged = (status: V2NIMLoginStatus): void => { if (status === V2NIMLoginStatus.V2NIM_LOGIN_STATUS_LOGOUT) { this.detachSdk() } }
    ChatCore.sdk.messageService!.on('onReceiveMessages', this.receiveMessages)
    ChatCore.sdk.messageService!.on('onReceiveMessagesModified', this.modifiedMessages)
    ChatCore.sdk.messageService!.on('onSendMessage', this.sendChanged)
    ChatCore.sdk.messageService!.on('onMessageRevokeNotifications', this.revokedMessages)
    ChatCore.sdk.messageService!.on('onMessageDeletedNotifications', this.deletedMessages)
    ChatCore.sdk.messageService!.on('onClearHistoryNotifications', this.clearedMessages)
    ChatCore.sdk.messageService!.on('onMessageQuickCommentNotification', this.quickCommentChanged)
    ChatCore.sdk.messageService!.on('onReceiveP2PMessageReadReceipts', this.p2pReceiptChanged)
    ChatCore.sdk.messageService!.on('onReceiveTeamMessageReadReceipts', this.teamReceiptChanged)
    ChatCore.sdk.notificationService?.on('onReceiveCustomNotifications', this.customNotifications)
    ChatCore.sdk.friendService!.on('onFriendAdded', this.friendChanged)
    ChatCore.sdk.friendService!.on('onFriendInfoChanged', this.friendChanged)
    ChatCore.sdk.friendService!.on('onFriendDeleted', this.friendDeleted)
    ChatCore.sdk.userService!.on('onUserProfileChanged', this.userChanged)
    ChatCore.sdk.userService!.on('onBlockListAdded', this.blockAdded)
    ChatCore.sdk.userService!.on('onBlockListRemoved', this.blockRemoved)
    ChatCore.sdk.subscriptionService.on('onUserStatusChanged', this.presenceChanged)
    ChatCore.sdk.teamService!.on('onTeamInfoUpdated', this.teamChanged)
    ChatCore.sdk.teamService!.on('onTeamDismissed', this.teamRemoved)
    ChatCore.sdk.teamService!.on('onTeamLeft', this.teamRemoved)
    ChatCore.sdk.teamService!.on('onTeamMemberInfoUpdated', this.membersChanged)
    ChatCore.sdk.teamService!.on('onTeamMemberJoined', this.membersChanged)
    ChatCore.sdk.teamService!.on('onTeamMemberLeft', this.membersRemoved)
    ChatCore.sdk.teamService!.on('onTeamMemberKicked', this.membersKicked)
    ChatCore.sdk.loginService.on('onLoginStatus', this.loginChanged)
  }

  private detachSdk(): void {
    if (this.sdkReady) {
      this.sessions.forEach((session: ChatSession): void => session.resetInput())
      try {
        ChatCore.sdk.messageService!.off('onReceiveMessages', this.receiveMessages)
        ChatCore.sdk.messageService!.off('onReceiveMessagesModified', this.modifiedMessages)
        ChatCore.sdk.messageService!.off('onSendMessage', this.sendChanged)
        ChatCore.sdk.messageService!.off('onMessageRevokeNotifications', this.revokedMessages)
        ChatCore.sdk.messageService!.off('onMessageDeletedNotifications', this.deletedMessages)
        ChatCore.sdk.messageService!.off('onClearHistoryNotifications', this.clearedMessages)
        ChatCore.sdk.messageService!.off('onMessageQuickCommentNotification', this.quickCommentChanged)
        ChatCore.sdk.messageService!.off('onReceiveP2PMessageReadReceipts', this.p2pReceiptChanged)
        ChatCore.sdk.messageService!.off('onReceiveTeamMessageReadReceipts', this.teamReceiptChanged)
        ChatCore.sdk.notificationService?.off('onReceiveCustomNotifications', this.customNotifications)
        ChatCore.sdk.friendService!.off('onFriendAdded', this.friendChanged)
        ChatCore.sdk.friendService!.off('onFriendInfoChanged', this.friendChanged)
        ChatCore.sdk.friendService!.off('onFriendDeleted', this.friendDeleted)
        ChatCore.sdk.userService!.off('onUserProfileChanged', this.userChanged)
        ChatCore.sdk.userService!.off('onBlockListAdded', this.blockAdded)
        ChatCore.sdk.userService!.off('onBlockListRemoved', this.blockRemoved)
        ChatCore.sdk.subscriptionService.off('onUserStatusChanged', this.presenceChanged)
        ChatCore.sdk.teamService!.off('onTeamInfoUpdated', this.teamChanged)
        ChatCore.sdk.teamService!.off('onTeamDismissed', this.teamRemoved)
        ChatCore.sdk.teamService!.off('onTeamLeft', this.teamRemoved)
        ChatCore.sdk.teamService!.off('onTeamMemberInfoUpdated', this.membersChanged)
        ChatCore.sdk.teamService!.off('onTeamMemberJoined', this.membersChanged)
        ChatCore.sdk.teamService!.off('onTeamMemberLeft', this.membersRemoved)
        ChatCore.sdk.teamService!.off('onTeamMemberKicked', this.membersKicked)
        ChatCore.sdk.loginService.off('onLoginStatus', this.loginChanged)
      } catch (error) { console.warn('NovaChat message listeners detached after SDK destroy') }
    }
    this.lifetime++; this.sdkReady = false; this.accountId = ''; this.requests.clear(); this.gateVersions.clear(); this.visible.clear()
    this.remoteTypingTimers.forEach((timer: number): void => clearTimeout(timer)); this.remoteTypingTimers.clear()
    this.localTypingTimers.forEach((timer: number): void => clearTimeout(timer)); this.localTypingTimers.clear()
    this.lastTyping.clear(); this.commentChanges.clear(); this.pendingReactions.clear(); this.recallWrites.clear(); this.recalledSources.clear(); this.historyAnchors.clear(); this.receiptRequests.clear()
    this.sessions.clear(); this.users.clear(); this.senderMembers.clear()
    this.userIdentityRevision++; this.userIdentityVersions.clear(); this.friendIdentityRevision++; this.friendIdentityVersions.clear(); this.memberIdentityRevision++
    this.saved = []; this.conversations = []; this.friends = []
  }
  static attach(context?: common.Context): void { if (context) { MessageState.shared.context = context }; MessageState.shared.attachSdk(context) }
  static detach(): void { MessageState.shared.detachSdk() }
  private alive(generation: number): boolean { return this.sdkReady && generation === this.lifetime }
  private target(session: ChatSession): string { return ChatCore.sdk.conversationIdUtil.parseConversationTargetId(session.conversationId) }
  private teamType(session: ChatSession): V2NIMTeamType { return ChatCore.sdk.conversationIdUtil.parseConversationType(session.conversationId) === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM ? V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER : V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL }
  session(conversationId: string): ChatSession {
    if (!conversationId) { return new ChatSession('') }
    let session = this.sessions.get(conversationId)
    if (!session) { session = new ChatSession(conversationId); this.sessions.set(conversationId, session) }
    return session
  }
  private wrap(messages: V2NIMMessage[], independent: boolean = false): MessageModel[] {
    return messages.filter((message: V2NIMMessage): boolean => independent || !this.recalledSources.has(this.recallKey(message)))
      .map((message: V2NIMMessage): MessageModel => {
      const session = this.sessions.get(message.conversationId)
      const existing = independent ? undefined : session?.messages.find(item => item.message.messageClientId === message.messageClientId) ??
        session?.media.find(item => item.message.messageClientId === message.messageClientId) ??
        session?.files.find(item => item.message.messageClientId === message.messageClientId) ??
        session?.searchResults.find(item => item.message.messageClientId === message.messageClientId)
      const model = existing ?? new MessageModel(message)
      model.message = message; this.bindSender(model)
      try { const ext = JSON.parse(message.localExtension || '{}') as RevokePayload; if (ext.revoke_message_local) { model.recalled = true; model.originalText = ext.originalText ?? '' } } catch (error) {}
      return model
    })
  }
  private ingest(messages: V2NIMMessage[]): void {
    const groups: Map<string, V2NIMMessage[]> = new Map<string, V2NIMMessage[]>()
    messages.forEach((message: V2NIMMessage): void => { if (this.sessions.has(message.conversationId)) { groups.set(message.conversationId, (groups.get(message.conversationId) ?? []).concat(message)) } })
    groups.forEach((items: V2NIMMessage[], id: string): void => {
      const models = this.wrap(items)
      this.sessions.get(id)?.upsert(models)
      this.hydrateReplies(models).catch(() => {})
    })
  }
  private receive(messages: V2NIMMessage[]): void {
    this.ingest(messages)
    this.hydrate(this.wrap(messages)).catch(() => {})
    this.sessions.forEach((session: ChatSession): void => {
      const items = messages.filter((message: V2NIMMessage): boolean => message.conversationId === session.conversationId)
      if (items.length > 0) {
        const models = this.wrap(items)
        this.loadQuickComments(models).catch(() => {})
        if (session.isGroup) { this.loadTeamReceipts(session, models).catch(() => {}) }
        if (this.visible.has(session.conversationId)) { this.markRead(session, items).catch(() => {}) }
      }
    })
  }
  private applyUsers(users: V2NIMUser[], revision?: number): void {
    if (revision === undefined) { this.userIdentityRevision++ }
    users.forEach((user: V2NIMUser): void => {
      if (revision === undefined) { this.userIdentityVersions.set(user.accountId, this.userIdentityRevision) }
      if (revision === undefined || (this.userIdentityVersions.get(user.accountId) ?? 0) <= revision) { this.users.set(user.accountId, user) }
    })
    this.sessions.forEach((session: ChatSession): void => {
      if (!session.isGroup) { session.peer = this.users.get(this.target(session)) ?? session.peer }
      session.mentionUsers = session.mentionUsers.map((user: V2NIMUser): V2NIMUser => this.users.get(user.accountId) ?? user)
      session.receiptUsers = session.receiptUsers.map((user: V2NIMUser): V2NIMUser => this.users.get(user.accountId) ?? user)
    })
    this.refreshSenders()
  }
  private bindSender(model: MessageModel): void {
    model.sender = this.users.get(model.message.senderId) ?? model.sender
    const session = this.sessions.get(model.message.conversationId)
    model.senderFriend = this.friends.find((friend: V2NIMFriend): boolean => friend.accountId === model.message.senderId) ??
      (session?.friend?.accountId === model.message.senderId ? session.friend : undefined)
    model.senderMember = this.senderMembers.get(`${model.message.conversationId}:${model.message.senderId}`)
  }
  /** 同一 SDK 身份引用同步到时间线、引用、搜索、收藏和合并转发，不复制 SDK 实体。 */
  private refreshSenders(models: MessageModel[] = []): void {
    const visited = new Set<MessageModel>()
    const visit = (model: MessageModel): void => {
      if (visited.has(model)) { return }
      visited.add(model); this.bindSender(model)
      if (model.reply) { visit(model.reply) }
      model.mergeMessages.forEach(visit)
    }
    models.forEach(visit)
    this.sessions.forEach((session: ChatSession): void => {
      session.messages.forEach(visit); session.searchResults.forEach(visit)
      session.media.forEach(visit); session.files.forEach(visit)
      if (session.reply) { visit(session.reply) }
    })
    this.saved.forEach((item: SavedMessage): void => { if (item.message) { visit(item.message) } })
  }
  /** 合并SDK原引用；每个账号的较新事件（含删除）优先于在途快照。 */
  private applyFriendSnapshot(items: V2NIMFriend[], revision: number, ids?: string[]): void {
    const affected = ids ? new Set<string>(ids) : undefined
    const current = new Map<string, V2NIMFriend>()
    this.friends.forEach((friend: V2NIMFriend): void => {
      if ((affected && !affected.has(friend.accountId)) || (this.friendIdentityVersions.get(friend.accountId) ?? 0) > revision) {
        current.set(friend.accountId, friend)
      }
    })
    items.forEach((friend: V2NIMFriend): void => {
      if ((this.friendIdentityVersions.get(friend.accountId) ?? 0) <= revision) { current.set(friend.accountId, friend) }
    })
    this.friends = Array.from(current.values())
    this.sessions.forEach((session: ChatSession): void => {
      const id = this.target(session)
      if (!session.isGroup && (!affected || affected.has(id))) { session.friend = current.get(id) }
    })
    this.refreshSenders()
  }
  private async hydrate(models: MessageModel[]): Promise<void> {
    const generation = this.lifetime
    for (const model of models) {
      if (model.message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_VIDEO && !model.videoCoverUri && model.message.attachment) {
        try {
          const cover = await ChatCore.sdk.storageUtil?.getVideoCoverUrl(model.message.attachment, { width: 480, height: 480 })
          if (!this.alive(generation)) { return }
          model.videoCoverUri = cover?.url ?? ''
        } catch (error) { /* 封面失败不阻断消息正文及真实附件预览。 */ }
      }
    }
    const ids = Array.from(new Set<string>(models.map((model: MessageModel): string => model.message.senderId)))
    for (let offset = 0; offset < ids.length; offset += 150) {
      const revision = this.userIdentityRevision
      const users = await ChatCore.sdk.userService!.getUserList(ids.slice(offset, offset + 150))
      if (!this.alive(generation)) { return }
      this.applyUsers(users, revision)
    }
    // 资料补齐失败不阻断消息；回调发生后不让较早的查询覆盖新身份。
    const friendRevision = this.friendIdentityRevision
    for (let offset = 0; offset < ids.length; offset += 100) {
      try {
        const batch = ids.slice(offset, offset + 100)
        const friends = await ChatCore.sdk.friendService!.getFriendByIds(batch)
        if (!this.alive(generation)) { return }
        this.applyFriendSnapshot(friends, friendRevision, batch)
      } catch (error) { /* 保留已取得的 SDK 身份资料。 */ }
    }
    const groups = new Map<string, string[]>()
    models.forEach((model: MessageModel): void => {
      if (this.sessions.get(model.message.conversationId)?.isGroup) {
        const senders = groups.get(model.message.conversationId) ?? []
        if (!senders.includes(model.message.senderId)) { senders.push(model.message.senderId) }
        groups.set(model.message.conversationId, senders)
      }
    })
    const memberRevision = this.memberIdentityRevision
    for (const id of Array.from(groups.keys())) {
      const session = this.sessions.get(id)
      if (!session) { continue }
      const senders = groups.get(id) ?? []
      for (let offset = 0; offset < senders.length; offset += 100) {
        try {
          const members = await ChatCore.sdk.teamService!.getTeamMemberListByIds(this.target(session),
            this.teamType(session), senders.slice(offset, offset + 100))
          if (!this.alive(generation)) { return }
          if (memberRevision === this.memberIdentityRevision) {
            members.forEach((member: V2NIMTeamMember): void => { this.senderMembers.set(`${id}:${member.accountId}`, member) })
          }
        } catch (error) { /* 群昵称缺失时按统一规则回退。 */ }
      }
    }
    this.refreshSenders(models)
    await this.hydrateReplies(models)
  }

  /** 历史、接收、发送状态和最终发送结果共用引用补齐。 */
  private async hydrateReplies(models: MessageModel[]): Promise<void> {
    const generation = this.lifetime
    const pending: MessageModel[] = []
    models.forEach((model: MessageModel): void => {
      const refer = replyReference(model.message)
      if (!refer || refer.messageClientId === model.message.messageClientId) { return }
      if (this.recalledSources.has(this.recallKey(refer))) { model.reply = undefined; model.replyMissing = true; return }
      if (model.reply?.message.messageClientId === refer.messageClientId) { return }
      const existing = this.find(refer.conversationId, refer.messageClientId)
      if (existing) { model.reply = existing; model.replyMissing = false }
      else { pending.push(model) }
    })
    if (pending.length === 0) { return }
    const refs = pending.map((model: MessageModel) => replyReference(model.message)!)
    try {
      const originals = await ChatCore.sdk.messageService!.getMessageListByRefers(refs)
      if (!this.alive(generation)) { return }
      const replyModels = this.wrap(originals)
      await this.hydrate(replyModels.filter((reply: MessageModel): boolean => !replyReference(reply.message)))
      if (!this.alive(generation)) { return }
      pending.forEach((model: MessageModel, index: number): void => {
        if (replyReference(model.message)?.messageClientId !== refs[index].messageClientId) { return }
        model.reply = replyModels.find((reply: MessageModel): boolean =>
          reply.message.messageClientId === refs[index].messageClientId)
        if (this.recalledSources.has(this.recallKey(refs[index]))) { model.reply = undefined }
        model.replyMissing = !model.reply
      })
    } catch (error) {
      if (this.alive(generation)) { pending.forEach((model: MessageModel): void => { model.replyMissing = true }) }
    }
  }
  private updateFriend(friend: V2NIMFriend): void {
    this.friendIdentityRevision++
    this.friendIdentityVersions.set(friend.accountId, this.friendIdentityRevision)
    this.friends = this.friends.some((item: V2NIMFriend): boolean => item.accountId === friend.accountId) ?
      this.friends.map((item: V2NIMFriend): V2NIMFriend => item.accountId === friend.accountId ? friend : item) : this.friends.concat(friend)
    this.sessions.forEach((session: ChatSession): void => {
      if (!session.isGroup && this.target(session) === friend.accountId) {
        this.gateVersions.set(session.conversationId, (this.gateVersions.get(session.conversationId) ?? 0) + 1)
        session.friend = friend; session.inputAllowed = false
        this.refreshGate(session).catch(() => { session.inputAllowed = false })
      }
    })
    this.refreshSenders()
  }
  private friendLost(accountId: string): void { this.friendIdentityRevision++; this.friendIdentityVersions.set(accountId, this.friendIdentityRevision); this.sessions.forEach((session: ChatSession): void => { if (!session.isGroup && this.target(session) === accountId) { this.gateVersions.set(session.conversationId, (this.gateVersions.get(session.conversationId) ?? 0) + 1) } }); this.friends = this.friends.filter((friend: V2NIMFriend): boolean => friend.accountId !== accountId); this.sessions.forEach((session: ChatSession): void => { if (!session.isGroup && this.target(session) === accountId) { session.friend = undefined; session.isFriend = false; session.inputAllowed = false; session.panel = ComposerPanel.None; session.closeMenu(); this.finishRecording(session, true).catch(() => {}) } }); this.refreshSenders() }
  private memberEvents(members: V2NIMTeamMember[], removed: boolean): void {
    this.memberIdentityRevision++
    members.forEach((member: V2NIMTeamMember): void => {
      this.sessions.forEach((session: ChatSession): void => {
        if (!session.isGroup || this.target(session) !== member.teamId) { return }
        const key = `${session.conversationId}:${member.accountId}`
        if (removed) { this.senderMembers.delete(key) } else { this.senderMembers.set(key, member) }
        session.receiptMembers = session.receiptMembers.filter(item => item.accountId !== member.accountId)
          .concat(removed ? [] : [member])
        // 其他成员变化不作废本人的权限查询；本人的新事件始终优先于旧查询。
        if (member.accountId === this.accountId) {
          this.gateVersions.set(session.conversationId, (this.gateVersions.get(session.conversationId) ?? 0) + 1)
          session.mineMember = removed ? undefined : member
          this.groupGate(session)
        }
        if (removed) {
          session.mentionUsers = session.mentionUsers.filter((user: V2NIMUser): boolean => user.accountId !== member.accountId)
          session.mentions = session.mentions.filter((mention: MentionRange): boolean => mention.accountId !== member.accountId)
        } else {
          const user = this.users.get(member.accountId)
          if (user && !session.mentionUsers.some((item: V2NIMUser): boolean => item.accountId === user.accountId)) { session.mentionUsers = session.mentionUsers.concat(user) }
        }
      })
    })
    this.refreshSenders()
  }
  private groupGate(session: ChatSession): void {
    const mine = session.mineMember
    const team = session.team
    session.inputAllowed = !!team && team.isValidTeam !== false && !!mine && mine.inTeam && !mine.chatBanned &&
      team.chatBannedMode !== 3 && (team.chatBannedMode !== 1 || mine.memberRole !== 0)
    if (!session.inputAllowed) { session.panel = ComposerPanel.None; this.finishRecording(session, true).catch(() => {}) }
  }
  private onCommentChange(model: MessageModel, comment: V2NIMMessageQuickComment, add: boolean): void {
    const change: CommentChange<V2NIMMessageQuickComment> = { operatorId: comment.operatorId, index: comment.index, add: add, comment: comment }
    const pending = this.commentChanges.get(model.message.messageClientId)
    if (pending) { pending.push(change) }
    model.reactions = applyCommentChange(model.reactions, change)
  }
  private commentEvent(notification: V2NIMMessageQuickCommentNotification): void { const refer = notification.quickComment.messageRefer; const model = this.find(refer.conversationId, refer.messageClientId); if (!model) { return }; this.onCommentChange(model, notification.quickComment, notification.operationType === 1) }
  private receiveTyping(items: V2NIMCustomNotification[]): void { items.forEach((item: V2NIMCustomNotification): void => { if (item.conversationType !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P) { return }; try { const payload = JSON.parse(item.content || '{}') as TypingPayload; const session = this.session(ChatCore.sdk.conversationIdUtil.p2pConversationId(item.senderId)); session.typing = payload.typing === 1; session.typingName = session.typing ? session.peer?.name ?? item.senderId : ''; const oldTimer = this.remoteTypingTimers.get(session.conversationId); if (oldTimer !== undefined) { clearTimeout(oldTimer) }; if (session.typing) { this.remoteTypingTimers.set(session.conversationId, setTimeout((): void => { session.typing = false; session.typingName = '' }, 3000)) } } catch (error) {} }) }
  private revokeEvents(items: V2NIMMessageRevokeNotification[]): void {
    items.forEach((item: V2NIMMessageRevokeNotification): void => {
      const model = this.find(item.messageRefer.conversationId, item.messageRefer.messageClientId)
      if (model) { model.originalText = model.message.isSelf && model.message.messageType === 0 ? model.copyText : ''; model.recalled = true }
      this.invalidateRecall(item.messageRefer)
      this.persistRecall(item.messageRefer, model, item.revokeAccountId).catch(() => {})
    })
  }
  private deleteEvents(items: V2NIMMessageDeletedNotification[]): void {
    items.forEach((item: V2NIMMessageDeletedNotification): void => {
      const session = this.sessions.get(item.messageRefer.conversationId)
      if (!session) { return }
      const id = item.messageRefer.messageClientId
      session.messages.forEach((model: MessageModel): void => { if (model.reply?.message.messageClientId === id) { model.reply = undefined; model.replyMissing = true } })
      session.messages = session.messages.filter((model: MessageModel): boolean => model.message.messageClientId !== id)
      session.media = session.media.filter((model: MessageModel): boolean => model.message.messageClientId !== id)
      session.files = session.files.filter((model: MessageModel): boolean => model.message.messageClientId !== id)
      session.searchResults = session.searchResults.filter((model: MessageModel): boolean => model.message.messageClientId !== id)
      if (session.reply?.message.messageClientId === id) { session.reply = undefined }
    })
  }
  private applyP2PReceipt(item: V2NIMP2PMessageReadReceipt): void { const session = this.sessions.get(item.conversationId); if (session) { session.messages.forEach((model: MessageModel): void => { if (model.message.isSelf && model.message.createTime <= item.timestamp) { model.p2pRead = true } }) } }
  private find(conversationId: string, id: string): MessageModel | undefined { return this.sessions.get(conversationId)?.find(id) }
  private upsert(message: V2NIMMessage): void { this.ingest([message]) }
  private async queryComments(models: MessageModel[]): Promise<void> {
    const generation = this.lifetime
    const eligible = models.filter((model: MessageModel): boolean =>
      !model.reactionBlocked && !model.recalled && !this.commentChanges.has(model.message.messageClientId))
    for (let offset = 0; offset < eligible.length; offset += 20) {
      const batch = eligible.slice(offset, offset + 20)
      batch.forEach((model: MessageModel): void => { this.commentChanges.set(model.message.messageClientId, []) })
      try {
        const result = await ChatCore.sdk.messageService!.getQuickCommentList(batch.map((model: MessageModel): V2NIMMessage => model.message))
        if (!this.alive(generation)) { return }
        batch.forEach((model: MessageModel): void => {
          model.reactions = mergeCommentQuery(result[model.message.messageClientId] ?? [], this.commentChanges.get(model.message.messageClientId) ?? [])
        })
      } finally { batch.forEach((model: MessageModel): void => { this.commentChanges.delete(model.message.messageClientId) }) }
    }
  }
  private async loadQuickComments(models: MessageModel[]): Promise<void> { try { await this.queryComments(models) } catch (error) {} }
  private async markRead(session: ChatSession, messages: V2NIMMessage[]): Promise<void> {
    if (!this.visible.has(session.conversationId) || !session.readBoundaryReady || session.loading) { return }
    const received = messages.filter((message: V2NIMMessage): boolean => !message.isSelf &&
      message.sendingState === V2NIMMessageSendingState.V2NIM_MESSAGE_SENDING_STATE_SUCCEEDED)
    if (session.isGroup) {
      const required = received.filter((message: V2NIMMessage): boolean => !!message.messageConfig?.readReceiptEnabled && !message.messageStatus.readReceiptSent)
      for (let offset = 0; offset < required.length; offset += 50) { await ChatCore.sdk.messageService!.sendTeamMessageReceipts(required.slice(offset, offset + 50)) }
    } else if (received.length > 0) {
      const latest = received.reduce((first: V2NIMMessage, second: V2NIMMessage): V2NIMMessage => first.createTime > second.createTime ? first : second)
      await ChatCore.sdk.messageService!.sendP2PMessageReceipt(latest)
    }
    if (ChatCore.localConversation) { await ChatCore.sdk.localConversationService!.clearUnreadCountByIds([session.conversationId]) }
    else { await ChatCore.sdk.conversationService!.clearUnreadCountByIds([session.conversationId]) }
    if (ChatCore.localConversation) { await ChatCore.sdk.localConversationService!.markConversationRead(session.conversationId) }
    else { await ChatCore.sdk.conversationService!.markConversationRead(session.conversationId) }
  }
  setVisible(session: ChatSession, visible: boolean): void { if (visible) { this.visible.add(session.conversationId); this.markRead(session, session.messages.map((model: MessageModel): V2NIMMessage => model.message)).catch(() => {}) } else { this.visible.delete(session.conversationId) } }
  /** 新建聊天目的页从空输入开始；历史重试/临时覆盖继续走openChat，不重置当前编辑。 */
  enterChat(session: ChatSession): Promise<void> {
    session.resetInput()
    return this.openChat(session)
  }
  async openChat(session: ChatSession): Promise<void> {
    if (!session.conversationId) { return }
    if (!this.sdkReady) { this.attachSdk(this.context) }
    const key = session.conversationId + ':history'
    const ticket = this.requests.begin(key)
    const generation = this.lifetime
    session.loading = true; session.failed = false; session.inputAllowed = false; session.readBoundaryReady = false
    session.unreadCount = 0; session.lastReadTime = 0; session.unreadLocating = false
    session.isGroup = ChatCore.sdk.conversationIdUtil.parseConversationType(session.conversationId) !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P
    try {
      const target = this.target(session)
      if (ChatCore.localConversation) {
        try { const conversation = await ChatCore.sdk.localConversationService!.getConversation(session.conversationId); if (this.alive(generation)) { session.conversation = conversation } } catch (error) {}
      } else {
        try { const conversation = await ChatCore.sdk.conversationService!.getConversation(session.conversationId); if (this.alive(generation)) { session.conversation = conversation } } catch (error) {}
      }
      if (!this.alive(generation) || !this.requests.current(key, ticket)) { return }
      // 在任何markRead之前冻结入页边界；后续SDK清未读不覆盖这个跳转快照。
      try {
        const readTime = ChatCore.localConversation ? await ChatCore.sdk.localConversationService!.getConversationReadTime(session.conversationId) :
          await ChatCore.sdk.conversationService!.getConversationReadTime(session.conversationId)
        if (!this.alive(generation) || !this.requests.current(key, ticket)) { return }
        if (readTime >= 0) { session.lastReadTime = readTime; session.unreadCount = session.conversation?.unreadCount ?? 0 }
      } catch (error) { session.unreadCount = 0 }
      session.readBoundaryReady = true
      try { await this.refreshGate(session) } catch (error) { session.inputAllowed = false }
      if (!this.alive(generation) || !this.requests.current(key, ticket)) { return }
      const result = await ChatCore.sdk.messageService!.getMessageListEx({ conversationId: session.conversationId,
        limit: 50, direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_DESC, onlyQueryLocal: false })
      if (!this.alive(generation) || !this.requests.current(key, ticket)) { return }
      // Listener may have delivered messages while the history request was pending.
      session.upsert(this.wrap(result.messages)); session.hasMore = result.hasMore
      if (result.anchorMessage) { this.historyAnchors.set(session.conversationId, result.anchorMessage) }
      await this.hydrate(session.messages)
      this.loadQuickComments(session.messages).catch(() => {})
      this.refreshReceipts(session).catch(() => {})
      if (!session.isGroup) {
        ChatCore.sdk.subscriptionService.subscribeUserStatus({ accountIds: [target], duration: 2592000, immediateSync: true }).catch(() => {})
      } else { this.teamUsers(session).then((users: V2NIMUser[]): void => { if (this.alive(generation)) { session.mentionUsers = users } }).catch(() => {}) }
    } catch (error) { if (this.alive(generation) && this.requests.current(key, ticket)) { session.failed = true } }
    finally {
      if (this.alive(generation) && this.requests.current(key, ticket)) {
        session.loading = false
        this.markRead(session, session.messages.map((model: MessageModel): V2NIMMessage => model.message)).catch(() => {})
      }
    }
  }
  private async teamUsers(session: ChatSession): Promise<V2NIMUser[]> {
    if (!session.team) { return [] }
    const generation = this.lifetime
    const ids: string[] = []
    let token = ''
    do {
      const page = await ChatCore.sdk.teamService!.getTeamMemberList(session.team.teamId, session.team.teamType,
        { limit: 100, nextToken: token, direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_ASC })
      if (!this.alive(generation)) { return [] }
      page.memberList.forEach((member: V2NIMTeamMember): void => { if (!ids.includes(member.accountId)) { ids.push(member.accountId) } })
      if (page.finished) { break }
      if (!page.nextToken || token === page.nextToken) { throw new Error('Team member cursor did not advance') }
      token = page.nextToken
    } while (true)
    const users: V2NIMUser[] = []
    for (let offset = 0; offset < ids.length; offset += 150) {
      const revision = this.userIdentityRevision
      const batch = await ChatCore.sdk.userService!.getUserList(ids.slice(offset, offset + 150))
      if (!this.alive(generation)) { return [] }
      this.applyUsers(batch, revision)
      users.push(...batch.map(user => this.users.get(user.accountId) ?? user))
    }
    return users
  }
  closeChat(session: ChatSession): void {
    this.setVisible(session, false)
    this.requests.invalidate(session.conversationId + ':history')
    session.loading = false
    this.stopTyping(session)
    session.resetInput()
  }
  async loadEarlier(session: ChatSession): Promise<void> {
    if (!session.hasMore || session.loading) { return }
    const anchor = this.historyAnchors.get(session.conversationId) ?? session.messages[0]?.message
    if (!anchor) { return }
    const key = session.conversationId + ':history'
    const ticket = this.requests.begin(key)
    session.loading = true
    try {
      const result = await ChatCore.sdk.messageService!.getMessageListEx({ conversationId: session.conversationId,
        limit: 50, anchorMessage: anchor, direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_DESC, onlyQueryLocal: false })
      if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
      const models = this.wrap(result.messages)
      session.upsert(models); session.hasMore = result.hasMore
      if (result.anchorMessage) { this.historyAnchors.set(session.conversationId, result.anchorMessage) }
      await this.hydrate(models); this.loadQuickComments(models).catch(() => {})
      if (session.isGroup) { this.loadTeamReceipts(session, models).catch(() => {}) }
    } catch (error) { if (this.requests.current(key, ticket)) { session.failed = true } }
    finally { if (this.requests.current(key, ticket)) { session.loading = false } }
  }
  private messageParams(conversationId: string, mentions: MentionRange[] = []): V2NIMSendMessageParams {
    const push: V2NIMMessagePushConfig = { pushEnabled: this.pushConfig.pushEnabled ?? true,
      pushNickEnabled: this.pushConfig.pushNickEnabled, pushContent: this.pushConfig.pushContent,
      pushPayload: this.pushConfig.pushPayload, forcePush: this.pushConfig.forcePush,
      forcePushContent: this.pushConfig.forcePushContent, forcePushAccountIds: this.pushConfig.forcePushAccountIds }
    if (mentions.length > 0) {
      push.forcePush = true
      push.forcePushAccountIds = mentions.some((mention: MentionRange): boolean => mention.all) ? undefined :
        Array.from(new Set<string>(mentions.map((mention: MentionRange): string => mention.accountId)))
    }
    const targetId = ChatCore.sdk.conversationIdUtil.parseConversationTargetId(conversationId)
    const type = ChatCore.sdk.conversationIdUtil.parseConversationType(conversationId)
    push.pushPayload = JSON.stringify(buildMessagePushPayload(type !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P, this.accountId, targetId))
    const params: V2NIMSendMessageParams = { pushConfig: push, messageConfig: { readReceiptEnabled: true } }
    return params
  }
  async sendPrepared(session: ChatSession, message: V2NIMMessage, reply?: V2NIMMessage, mentions: MentionRange[] = []): Promise<boolean> {
    if (!this.sdkReady || !session.inputAllowed || session.isGroup && !session.mineMember || new MessageModel(message).multiLine) { return false }
    if (reply && (!canReply(reply.messageType, session.find(reply.messageClientId)?.recalled ?? false, reply.sendingState))) { return false }
    const generation = this.lifetime
    try {
      await this.refreshGate(session)
      if (!this.alive(generation) || !session.inputAllowed) { return false }
      const pending = session.find(message.messageClientId)
      if (pending) { pending.transferProgress = 0 }
      const params = this.messageParams(session.conversationId, mentions)
      const result = reply ?
        await ChatCore.sdk.messageService!.replyMessage(message, reply, params,
          (percentage: number): void => { const model = session.find(message.messageClientId); if (model && this.alive(generation)) { model.transferProgress = percentage * 100 } }) :
        await ChatCore.sdk.messageService!.sendMessage(message, session.conversationId, params,
          (percentage: number): void => { const model = session.find(message.messageClientId); if (model && this.alive(generation)) { model.transferProgress = percentage * 100 } })
      if (!this.alive(generation)) { return false }
      this.upsert(result.message)
      this.refreshReceipts(session).catch(() => {})
      const success = result.message.sendingState === V2NIMMessageSendingState.V2NIM_MESSAGE_SENDING_STATE_SUCCEEDED
      session.actionFailed = !success
      return success
    } catch (error) { if (this.alive(generation)) { session.actionFailed = true } return false }
  }
  async createImageMessage(path: string, _session: ChatSession): Promise<V2NIMMessage> {
    return ChatCore.sdk.messageCreator.createImageMessage(path)
  }
  async createVideoMessage(path: string, _session: ChatSession): Promise<V2NIMMessage> {
    return ChatCore.sdk.messageCreator.createVideoMessage(path)
  }
  async createFileMessage(path: string, _session: ChatSession): Promise<V2NIMMessage> {
    return ChatCore.sdk.messageCreator.createFileMessage(path)
  }
  async createAudioMessage(path: string, _session: ChatSession): Promise<V2NIMMessage> {
    return ChatCore.sdk.messageCreator.createAudioMessage(path)
  }
  createLocationMessage(data: sceneMap.LocationChoosingResult, _session: ChatSession): V2NIMMessage {
    const message = ChatCore.sdk.messageCreator.createLocationMessage(data.location.latitude, data.location.longitude, data.address)
    message.text = data.name ?? ''
    return message
  }
  async sendText(session: ChatSession): Promise<boolean> {
    const text = session.draft
    const mentions = session.mentions.slice()
    const reply = session.reply
    if (!text.trim() || session.sending || !session.inputAllowed) { return false }
    session.sending = true; session.actionFailed = false
    // 点发送立即清空草稿、@ 与引用，不等 SDK 返回；期间新输入不受旧发送影响。
    session.draft = ''
    session.mentions = []
    session.cursorPosition = 0
    session.draftRevision++
    if (session.reply === reply) { session.reply = undefined }
    try {
      const message = ChatCore.sdk.messageCreator.createTextMessage(text)
      if (mentions.length > 0) { message.serverExtension = JSON.stringify(mentionExtension(mentions)) }
      const success = await this.sendPrepared(session, message, reply?.message, mentions)
      if (success) { this.stopTyping(session) }
      else if (session.draft.length === 0 && session.reply === undefined && session.inputAllowed) {
        // 发送失败且期间没有新输入：恢复本次草稿与引用，允许原地重试。
        session.draft = text
        session.mentions = mentions
        session.cursorPosition = text.length
        session.draftRevision++
        session.reply = reply
      }
      return success
    } finally { session.sending = false }
  }
  async sendCustom(session: ChatSession, input: string): Promise<boolean> {
    if (!CustomMessageExtension.formatter || !session.inputAllowed || !this.sdkReady) { return false }
    try {
      const raw = CustomMessageExtension.formatter.formatSend(input)
      const value = JSON.parse(raw) as Record<string, number>
      // 内置协议不能由客户格式化器覆盖；102始终没有创建发送入口。
      if (value['type'] === 101 || value['type'] === 102) { return false }
      const message = ChatCore.sdk.messageCreator.createCustomMessage('', raw)
      return this.sendPrepared(session, message)
    } catch (error) { session.actionFailed = true; return false }
  }
  async retryMessage(session: ChatSession, model: MessageModel): Promise<boolean> {
    if (model.message.sendingState !== V2NIMMessageSendingState.V2NIM_MESSAGE_SENDING_STATE_FAILED || !session.inputAllowed) { return false }
    return this.sendPrepared(session, model.message, model.reply?.message)
  }
  async deleteMessages(session: ChatSession, messages: MessageModel[]): Promise<boolean> {
    if (messages.length === 0 || messages.some((model: MessageModel): boolean => model.message.conversationId !== session.conversationId)) { return false }
    try {
      for (let offset = 0; offset < messages.length; offset += 50) {
        const batch = messages.slice(offset, offset + 50).map((model: MessageModel): V2NIMMessage => model.message)
        await ChatCore.sdk.messageService!.deleteMessages(batch, undefined, false)
        const ids = batch.map((message: V2NIMMessage): string => message.messageClientId)
        session.messages = session.messages.filter((model: MessageModel): boolean => !ids.includes(model.message.messageClientId))
        session.media = session.media.filter((model: MessageModel): boolean => !ids.includes(model.message.messageClientId))
        session.files = session.files.filter((model: MessageModel): boolean => !ids.includes(model.message.messageClientId))
        session.searchResults = session.searchResults.filter((model: MessageModel): boolean => !ids.includes(model.message.messageClientId))
      }
      session.closeMenu(); session.endSelection(); return true
    } catch (error) { session.actionFailed = true; return false }
  }
  async recallMessage(session: ChatSession, model: MessageModel): Promise<boolean> {
    if (!canReply(model.message.messageType, model.recalled, model.message.sendingState) ||
      !canRecall(model.message.isSelf, model.recalled, model.message.sendingState !== V2NIMMessageSendingState.V2NIM_MESSAGE_SENDING_STATE_SUCCEEDED,
        model.message.createTime, Date.now(), this.recallWindow, model.message.messageType)) { return false }
    try {
      const message = model.message
      const generation = this.lifetime
      const original = message.messageType === 0 ? model.copyText : ''
      await ChatCore.sdk.messageService!.revokeMessage(message)
      if (!this.alive(generation)) { return false }
      model.originalText = original; model.recalled = true
      this.invalidateRecall(message)
      const stored = await this.persistRecall(message, model, this.accountId)
      if (!this.alive(generation)) { return false }
      session.closeMenu(); session.actionFailed = !stored; return stored !== undefined
    } catch (error) { session.actionFailed = true; return false }
  }
  async saveMessages(session: ChatSession, models: MessageModel[]): Promise<boolean> {
    if (models.length === 0 || !models.every((model: MessageModel): boolean => canSave(model.message.messageType, model.recalled, model.message.sendingState))) { return false }
    try {
      for (const model of models) {
        const serialized = ChatCore.sdk.messageConverter.messageSerialization(model.message)
        if (!serialized) { throw new Error('Message serialization failed') }
        const payload: SavedPayload = { message: serialized, conversationName: session.title, senderName: model.senderName, avatar: model.senderAvatar }
        await ChatCore.sdk.messageService!.addCollection({ collectionType: model.message.messageType + 1000,
          collectionData: JSON.stringify(payload), uniqueId: model.message.messageServerId || model.message.messageClientId })
      }
      session.closeMenu(); session.endSelection(); return true
    } catch (error) { session.actionFailed = true; return false }
  }
  async toggleReaction(session: ChatSession, model: MessageModel, index: number): Promise<boolean> {
    if (!canReact(model.message.messageType, model.recalled, model.reactionBlocked) || !Number.isInteger(index) || index < 1 || index > 112) { return false }
    const key = `${model.message.messageClientId}:${index}`
    if (this.pendingReactions.has(key)) { return false }
    this.pendingReactions.add(key)
    try {
      const mine = model.reactions.some((comment: V2NIMMessageQuickComment): boolean => comment.operatorId === this.accountId && comment.index === index)
      if (mine) { await ChatCore.sdk.messageService!.removeQuickComment(model.message, index) }
      else { await ChatCore.sdk.messageService!.addQuickComment(model.message, index) }
      // SDK response/query updates real server state; never increment a count optimistically.
      if (!mine) { await this.loadQuickComments([model]) }; session.closeMenu(); return true
    } catch (error) { session.actionFailed = true; return false }
    finally { this.pendingReactions.delete(key) }
  }
  async searchText(session: ChatSession, text: string = session.searchText): Promise<void> {
    const query = text.trim()
    const key = session.conversationId + ':text'
    const ticket = this.requests.begin(key)
    session.searchLoadingMore = false
    if (!query) {
      session.searchResults = []; session.searchLoading = false; session.searchFailed = false
      session.searchHasMore = false; session.searchNextPageToken = ''
      return
    }
    session.searchLoading = true; session.searchFailed = false
    try {
      const page = await this.localSearchPage(session, [V2NIMMessageType.V2NIM_MESSAGE_TYPE_TEXT], query, '')
      if (!this.sdkReady || !this.requests.current(key, ticket) || session.searchText.trim() !== query) { return }
      session.searchResults = this.wrap(page.messages)
      session.searchNextPageToken = page.nextPageToken; session.searchHasMore = page.hasMore
      await this.hydrate(session.searchResults)
    } catch (error) { if (this.requests.current(key, ticket)) { session.searchFailed = true } }
    finally { if (this.requests.current(key, ticket)) { session.searchLoading = false } }
  }
  async loadMoreSearchText(session: ChatSession): Promise<void> {
    const query = session.searchText.trim()
    if (!query || session.searchLoading || session.searchLoadingMore || !session.searchHasMore || !session.searchNextPageToken) { return }
    const key = session.conversationId + ':text'
    const ticket = this.requests.begin(key)
    session.searchLoadingMore = true
    try {
      const page = await this.localSearchPage(session, [V2NIMMessageType.V2NIM_MESSAGE_TYPE_TEXT], query, session.searchNextPageToken)
      if (!this.sdkReady || !this.requests.current(key, ticket) || session.searchText.trim() !== query) { return }
      const known = new Set<string>(session.searchResults.map((model: MessageModel): string => model.message.messageClientId))
      const models = this.wrap(page.messages.filter((message: V2NIMMessage): boolean => !known.has(message.messageClientId)))
      session.searchResults = session.searchResults.concat(models)
      session.searchNextPageToken = page.nextPageToken; session.searchHasMore = page.hasMore
      await this.hydrate(models)
    } catch (error) { if (this.requests.current(key, ticket)) { session.searchFailed = true } }
    finally { if (this.requests.current(key, ticket)) { session.searchLoadingMore = false } }
  }
  async searchLocalMedia(session: ChatSession): Promise<void> {
    const key = session.conversationId + ':media'; const ticket = this.requests.begin(key)
    session.localSearchLoading = true; session.localSearchFailed = false; session.mediaLoadingMore = false
    try {
      const page = await this.localSearchPage(session, [V2NIMMessageType.V2NIM_MESSAGE_TYPE_IMAGE, V2NIMMessageType.V2NIM_MESSAGE_TYPE_VIDEO], '', '')
      if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
      session.media = this.wrap(page.messages); session.mediaNextPageToken = page.nextPageToken; session.mediaHasMore = page.hasMore
      await this.hydrate(session.media)
    } catch (error) { if (this.requests.current(key, ticket)) { session.localSearchFailed = true } }
    finally { if (this.requests.current(key, ticket)) { session.localSearchLoading = false } }
  }
  async loadMoreLocalMedia(session: ChatSession): Promise<void> {
    if (session.mediaLoadingMore || !session.mediaHasMore || !session.mediaNextPageToken) { return }
    const key = session.conversationId + ':media'; const ticket = this.requests.begin(key)
    session.mediaLoadingMore = true
    try {
      const page = await this.localSearchPage(session, [V2NIMMessageType.V2NIM_MESSAGE_TYPE_IMAGE, V2NIMMessageType.V2NIM_MESSAGE_TYPE_VIDEO], '', session.mediaNextPageToken)
      if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
      const known = new Set<string>(session.media.map((model: MessageModel): string => model.message.messageClientId))
      const models = this.wrap(page.messages.filter((message: V2NIMMessage): boolean => !known.has(message.messageClientId)))
      session.media = session.media.concat(models)
      session.mediaNextPageToken = page.nextPageToken; session.mediaHasMore = page.hasMore
      await this.hydrate(models)
    } catch (error) { if (this.requests.current(key, ticket)) { session.localSearchFailed = true } }
    finally { if (this.requests.current(key, ticket)) { session.mediaLoadingMore = false } }
  }
  async searchLocalFiles(session: ChatSession): Promise<void> {
    const key = session.conversationId + ':files'; const ticket = this.requests.begin(key)
    session.localSearchLoading = true; session.localSearchFailed = false; session.filesLoadingMore = false
    try {
      const page = await this.localSearchPage(session, [V2NIMMessageType.V2NIM_MESSAGE_TYPE_FILE], '', '')
      if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
      session.files = this.wrap(page.messages); session.filesNextPageToken = page.nextPageToken; session.filesHasMore = page.hasMore
      await this.hydrate(session.files)
    } catch (error) { if (this.requests.current(key, ticket)) { session.localSearchFailed = true } }
    finally { if (this.requests.current(key, ticket)) { session.localSearchLoading = false } }
  }
  async loadMoreLocalFiles(session: ChatSession): Promise<void> {
    if (session.filesLoadingMore || !session.filesHasMore || !session.filesNextPageToken) { return }
    const key = session.conversationId + ':files'; const ticket = this.requests.begin(key)
    session.filesLoadingMore = true
    try {
      const page = await this.localSearchPage(session, [V2NIMMessageType.V2NIM_MESSAGE_TYPE_FILE], '', session.filesNextPageToken)
      if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
      const known = new Set<string>(session.files.map((model: MessageModel): string => model.message.messageClientId))
      const models = this.wrap(page.messages.filter((message: V2NIMMessage): boolean => !known.has(message.messageClientId)))
      session.files = session.files.concat(models)
      session.filesNextPageToken = page.nextPageToken; session.filesHasMore = page.hasMore
      await this.hydrate(models)
    } catch (error) { if (this.requests.current(key, ticket)) { session.localSearchFailed = true } }
    finally { if (this.requests.current(key, ticket)) { session.filesLoadingMore = false } }
  }
  async readReceipts(session: ChatSession, model: MessageModel): Promise<void> {
    const key = session.conversationId + ':receipts'
    const ticket = this.requests.begin(key)
    session.receiptDetail = undefined; session.receiptLoading = true; session.receiptFailed = false
    try {
      if (session.isGroup) {
        const detail = await ChatCore.sdk.messageService!.getTeamMessageReceiptDetail(model.message)
        if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
        session.receiptDetail = detail; session.receiptLoading = false
        session.receiptUsers = []; session.receiptMembers = []
        const ids = Array.from(new Set<string>(detail.readAccountList.concat(detail.unreadAccountList)))
        for (let offset = 0; offset < ids.length; offset += 150) {
          const revision = this.userIdentityRevision
          try {
            const batch = await ChatCore.sdk.userService!.getUserList(ids.slice(offset, offset + 150))
            if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
            this.applyUsers(batch, revision)
            session.receiptUsers = session.receiptUsers.concat(batch.map(user => this.users.get(user.accountId) ?? user))
          } catch (_) { /* 身份资料失败不隐藏已取得的真实回执；按账号ID回退。 */ }
          if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
        }
        for (let offset = 0; offset < ids.length; offset += 100) {
          const batch = ids.slice(offset, offset + 100)
          const friendRevision = this.friendIdentityRevision
          try {
            const friends = await ChatCore.sdk.friendService!.getFriendByIds(batch)
            if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
            this.applyFriendSnapshot(friends, friendRevision, batch)
          } catch (_) { /* 真实回执保持可用，缺失备注按统一身份规则回退。 */ }
          if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
          const memberRevision = this.memberIdentityRevision
          try {
            const members = await ChatCore.sdk.teamService!.getTeamMemberListByIds(this.target(session), this.teamType(session), batch)
            if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
            if (memberRevision === this.memberIdentityRevision) {
              members.forEach(member => this.senderMembers.set(`${session.conversationId}:${member.accountId}`, member))
            }
          } catch (_) { /* 退群成员允许使用用户资料或ID，不复制、伪造群成员。 */ }
          if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
        }
        const receiptMembers: V2NIMTeamMember[] = []
        ids.forEach(id => { const member = this.senderMembers.get(`${session.conversationId}:${id}`); if (member) { receiptMembers.push(member) } })
        session.receiptMembers = receiptMembers
      } else { const read = await ChatCore.sdk.messageService!.isPeerRead(model.message); if (this.requests.current(key, ticket)) { model.p2pRead = read } }
    } catch (error) { if (this.requests.current(key, ticket)) { session.receiptFailed = true } }
    finally { if (this.requests.current(key, ticket)) { session.receiptLoading = false } }
  }
  async loadMerge(_session: ChatSession, model: MessageModel): Promise<void> { if (!model.merge || !this.context) { model.mergeFailed = true; return }; model.mergeLoading = true; model.mergeFailed = false; try { const messages = await MergeFiles.load(this.context, model.merge); model.mergeMessages = this.wrap(messages, true); await this.hydrate(model.mergeMessages) } catch (error) { model.mergeFailed = true } finally { model.mergeLoading = false } }
  async loadForwardTargets(): Promise<void> {
    const ticket = this.requests.begin('forward-targets')
    const friendRevision = this.friendIdentityRevision
    this.targetLoading = true; this.targetFailed = false
    try {
      const friends = await ChatCore.sdk.friendService!.getFriendList()
      if (!this.sdkReady || !this.requests.current('forward-targets', ticket)) { return }
      this.applyFriendSnapshot(friends, friendRevision)
      const conversations: MessageConversation[] = []
      let offset = 0
      do {
        const result = ChatCore.localConversation ? await ChatCore.sdk.localConversationService!.getConversationList(offset, 100) :
          await ChatCore.sdk.conversationService!.getConversationList(offset, 100)
        if (!this.sdkReady || !this.requests.current('forward-targets', ticket)) { return }
        conversations.push(...result.conversationList)
        if (result.finished) { break }
        if (result.offset === offset) { throw new Error('Conversation cursor did not advance') }
        offset = result.offset
      } while (true)
      this.conversations = conversations
    } catch (error) { if (this.requests.current('forward-targets', ticket)) { this.targetFailed = true } }
    finally { if (this.requests.current('forward-targets', ticket)) { this.targetLoading = false } }
  }
  async forwardMessages(session: ChatSession, models: MessageModel[], targetId: string, mode: ForwardMode, note: string, attempt: ForwardAttempt = new ForwardAttempt()): Promise<boolean> {
    if (models.length === 0 || !session.inputAllowed || !attempt.current()) { return false }
    const generation = this.lifetime
    try {
      await this.refreshGate(session)
      if (!this.alive(generation) || !attempt.current() || !session.inputAllowed) { return false }
      const conversationId = await this.startChat(targetId, false)
      if (!conversationId || !this.alive(generation) || !attempt.current()) { return false }
      const targetSession = this.session(conversationId)
      const originals = models.map((model: MessageModel): V2NIMMessage => model.message)
        .sort((first: V2NIMMessage, second: V2NIMMessage): number => first.createTime - second.createTime)
      attempt.bind(`${generation}:${this.accountId}:${session.conversationId}:${targetId}:${mode}:${originals.map(item => item.messageClientId).join(',')}`, note.trim())
      if (mode === ForwardMode.Normal) {
        if (originals.length > 10 || !models.every((model: MessageModel): boolean =>
          canForward(model.message.messageType, model.recalled, model.forwardBlocked, model.customType))) { return false }
        for (const original of originals) {
          if (attempt.completedIds.has(original.messageClientId)) { continue }
          const message = attempt.prepared.get(original.messageClientId) ?? ChatCore.sdk.messageCreator.createForwardMessage(original)
          if (!message) { throw new Error('Forward creation failed') }
          attempt.prepared.set(original.messageClientId, message)
          // Only the creator's new SDK entity is edited; preserve source message metadata.
          message.threadReply = undefined
          try {
            const extension = JSON.parse(message.serverExtension || '{}') as Record<string, Object | undefined>
            extension['yxAitMsg'] = undefined; extension['yxReplyMsg'] = undefined
            message.serverExtension = JSON.stringify(extension)
          } catch (error) { message.serverExtension = undefined }
          const success = await this.sendPrepared(targetSession, message)
          if (!this.alive(generation) || !attempt.current()) { return false }
          if (!success) { throw new Error('Forward rejected') }
          attempt.completedIds.add(original.messageClientId)
        }
      } else if (mode === ForwardMode.Merge) {
        if (!this.context || originals.length > 100 || !models.every((model: MessageModel): boolean =>
          canMergeForward(model.message.messageType, model.recalled, model.forwardBlocked, model.merge?.depth ?? 0))) { return false }
        if (!attempt.merged) {
          if (!attempt.mergedMessage) {
            await this.hydrate(models)
            if (!this.alive(generation) || !attempt.current()) { return false }
            attempt.mergedMessage = await MergeFiles.create(this.context, originals, this.users, session.title,
              (message: V2NIMMessage): string => this.messageSummary(message))
          }
          if (!this.alive(generation) || !attempt.current()) { return false }
          const success = await this.sendPrepared(targetSession, attempt.mergedMessage)
          if (!this.alive(generation) || !attempt.current()) { return false }
          if (!success) { throw new Error('Merged forward rejected') }
          attempt.merged = true
        }
      } else { return false }
      if (note.trim() && !attempt.noteSent) {
        if (!attempt.noteMessage) { attempt.noteMessage = ChatCore.sdk.messageCreator.createTextMessage(note.trim()) }
        const success = await this.sendPrepared(targetSession, attempt.noteMessage)
        if (!this.alive(generation) || !attempt.current()) { return false }
        if (!success) { throw new Error('Forward note rejected') }
        attempt.noteSent = true
      }
      session.closeMenu(); session.endSelection(); return true
    } catch (error) { if (this.alive(generation)) { session.actionFailed = true }; return false }
  }
  async startChat(targetId: string, friend: boolean): Promise<string> {
    if (!this.sdkReady) { return '' }
    const generation = this.lifetime
    try {
      const conversationId = friend ? ChatCore.sdk.conversationIdUtil.p2pConversationId(targetId) : targetId
      const type = ChatCore.sdk.conversationIdUtil.parseConversationType(conversationId)
      if (type !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P && type !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_TEAM &&
        type !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM) { return '' }
      const session = this.session(conversationId)
      session.isGroup = type !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P
      await this.refreshGate(session)
      if (!this.alive(generation) || !session.inputAllowed) { return '' }
      if (ChatCore.localConversation) { await ChatCore.sdk.localConversationService!.createConversation(conversationId) }
      else { await ChatCore.sdk.conversationService!.createConversation(conversationId) }
      return this.alive(generation) ? conversationId : ''
    } catch (error) { this.targetFailed = true; return '' }
  }
  async loadCollections(): Promise<void> {
    const ticket = this.requests.begin('collections')
    this.savedLoading = true; this.savedFailed = false
    try {
      const collections: V2NIMCollection[] = []; let anchor: V2NIMCollection | undefined; let previous = ''
      do {
        const page = await ChatCore.sdk.messageService!.getCollectionListByOption({ limit: 100, direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_DESC, anchorCollection: anchor })
        if (!this.sdkReady || !this.requests.current('collections', ticket)) { return }
        collections.push(...page)
        if (page.length === 0 || page[page.length - 1].collectionId === previous || page.length < 100) { break }
        previous = page[page.length - 1].collectionId; anchor = page[page.length - 1]
      } while (this.sdkReady)
      this.saved = collections.map((collection: V2NIMCollection): SavedMessage => {
        const saved = new SavedMessage(collection)
        try { const payload = JSON.parse(collection.collectionData) as SavedPayload; const message = ChatCore.sdk.messageConverter.messageDeserialization(payload.message); if (message) { saved.message = this.wrap([message], true)[0] } } catch (error) {}
        return saved
      })
    } catch (error) { if (this.requests.current('collections', ticket)) { this.savedFailed = true } } finally { if (this.requests.current('collections', ticket)) { this.savedLoading = false } }
  }
  async removeCollection(item: SavedMessage): Promise<boolean> {
    const generation = this.lifetime
    try {
      await ChatCore.sdk.messageService!.removeCollections([item.collection])
      if (!this.alive(generation)) { return false }
      this.saved = this.saved.filter((saved: SavedMessage): boolean => saved.collection.collectionId !== item.collection.collectionId)
      return true
    } catch (error) { if (this.alive(generation)) { this.savedFailed = true }; return false }
  }
  async requestFriend(session: ChatSession): Promise<boolean> {
    if (session.isGroup || session.isFriend || session.blocked || !ChatCore.sdk.friendService) { return false }
    try { await ChatCore.sdk.friendService.addFriend(this.target(session), { addMode: V2NIMFriendAddMode.V2NIM_FRIEND_MODE_TYPE_APPLY, postscript: '' }); return true }
    catch (error) { session.actionFailed = true; return false }
  }
  typing(session: ChatSession): void {
    if (!session.inputAllowed || session.isGroup || !ChatCore.sdk.notificationService) { return }
    if (!session.draft.trim()) { this.stopTyping(session); return }
    const old = this.localTypingTimers.get(session.conversationId)
    if (old !== undefined) { clearTimeout(old) }
    this.localTypingTimers.set(session.conversationId, setTimeout((): void => { this.stopTyping(session) }, 3000))
    const now = Date.now(); const previous = this.lastTyping.get(session.conversationId) ?? 0
    if (now - previous < 2000) { return }
    this.lastTyping.set(session.conversationId, now)
    ChatCore.sdk.notificationService.sendCustomNotification(session.conversationId, JSON.stringify({ typing: 1 }), {
      notificationConfig: { offlineEnabled: false, unreadEnabled: false },
      pushConfig: { pushEnabled: false, pushNickEnabled: false, pushContent: '', pushPayload: '', forcePush: false, forcePushContent: '', forcePushAccountIds: [] },
      routeConfig: { routeEnabled: false, routeEnvironment: '' }
    }).catch(() => {})
  }
  async locateMessage(session: ChatSession, id: string): Promise<void> {
    if (!id) { return }
    const key = session.conversationId + ':locate'; const ticket = this.requests.begin(key)
    try {
      if (!timelineContains(session.messages.map((model: MessageModel): string => model.message.messageClientId), id)) {
        const found = await ChatCore.sdk.messageService!.getMessageListByIds([id])
        const target = found.find((message: V2NIMMessage): boolean => message.conversationId === session.conversationId)
        if (!target) { session.actionFailed = true; return }
        const before = await ChatCore.sdk.messageService!.getMessageList({ conversationId: session.conversationId, anchorMessage: target,
          direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_DESC, limit: 25 })
        const after = await ChatCore.sdk.messageService!.getMessageList({ conversationId: session.conversationId, anchorMessage: target,
          direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_ASC, limit: 25 })
        if (!this.sdkReady || !this.requests.current(key, ticket)) { return }
        const models = this.wrap(before.concat(target).concat(after))
        session.upsert(models); await this.hydrate(models); this.loadQuickComments(models).catch(() => {})
      }
      if (this.requests.current(key, ticket)) { session.locate(id) }
    } catch (error) { if (this.requests.current(key, ticket)) { session.actionFailed = true } }
  }
  async locateUnread(session: ChatSession): Promise<void> {
    if (!session.readBoundaryReady || session.unreadCount <= 0 || session.unreadLocating) { return }
    const key = session.conversationId + ':unread'; const ticket = this.requests.begin(key)
    const generation = this.lifetime
    session.unreadLocating = true; session.actionFailed = false
    try {
      const result = await ChatCore.sdk.messageService!.getMessageListEx({ conversationId: session.conversationId,
        beginTime: session.lastReadTime + 1, limit: 1, direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_ASC,
        strictMode: false, onlyQueryLocal: false })
      if (!this.alive(generation) || !this.requests.current(key, ticket)) { return }
      const target = result.messages.find((message: V2NIMMessage): boolean => message.createTime > session.lastReadTime)
      if (!target) { session.actionFailed = true; return }
      const before = await ChatCore.sdk.messageService!.getMessageListEx({ conversationId: session.conversationId,
        anchorMessage: target, limit: 25, direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_DESC, onlyQueryLocal: false })
      const after = await ChatCore.sdk.messageService!.getMessageListEx({ conversationId: session.conversationId,
        anchorMessage: target, limit: 25, direction: V2NIMQueryDirection.V2NIM_QUERY_DIRECTION_ASC, onlyQueryLocal: false })
      if (!this.alive(generation) || !this.requests.current(key, ticket)) { return }
      const models = this.wrap(before.messages.concat(target).concat(after.messages))
      session.upsert(models); await this.hydrate(models)
      if (!this.alive(generation) || !this.requests.current(key, ticket)) { return }
      this.loadQuickComments(models).catch(() => {})
      session.locate(target.messageClientId); session.unreadCount = 0
    } catch (error) { if (this.alive(generation) && this.requests.current(key, ticket)) { session.actionFailed = true } }
    finally { if (this.alive(generation) && this.requests.current(key, ticket)) { session.unreadLocating = false } }
  }
  async chooseMedia(session: ChatSession): Promise<void> {
    if (!session.inputAllowed) { return }
    try { await this.platform.chooseMedia?.(session) } catch (error) { session.actionFailed = true }
  }
  async captureMedia(session: ChatSession): Promise<void> {
    if (!session.inputAllowed) { return }
    try { await this.platform.captureMedia?.(session) } catch (error) { session.actionFailed = true }
  }
  async chooseImage(session:ChatSession):Promise<void>{if(session.inputAllowed)await this.platform.chooseImage?.(session)}
  async chooseVideo(session:ChatSession):Promise<void>{if(session.inputAllowed)await this.platform.chooseVideo?.(session)}
  async chooseFile(session:ChatSession):Promise<void>{if(session.inputAllowed)await this.platform.chooseFile?.(session)}
  async chooseLocation(session:ChatSession):Promise<void>{if(session.inputAllowed)await this.platform.chooseLocation?.(session)}
  async takePhoto(session: ChatSession): Promise<void> {
    if (!session.inputAllowed) { return }
    try { await this.platform.takePhoto?.(session) } catch (error) { session.actionFailed = true }
  }
  async takeVideo(session: ChatSession): Promise<void> {
    if (!session.inputAllowed) { return }
    try { await this.platform.takeVideo?.(session) } catch (error) { session.actionFailed = true }
  }
  async startRecording(session: ChatSession): Promise<void> {
    if (!session.inputAllowed || session.recording || !this.platform.startRecording) { return }
    session.recordingHeld = true
    try {
      session.recording = await this.platform.startRecording(session)
      if (session.recording && (!session.recordingHeld || !session.inputAllowed)) { await this.finishRecording(session, true) }
    } catch (error) { session.actionFailed = true }
  }
  async finishRecording(session: ChatSession, cancel: boolean): Promise<void> {
    session.recordingHeld = false
    if (!session.recording || !this.platform.finishRecording) { return }
    try { const success = await this.platform.finishRecording(session, cancel || !session.inputAllowed); session.actionFailed = !success }
    catch (error) { session.actionFailed = true }
    finally { session.recording = false; session.recordingSeconds = 0; session.recordingCancel = false }
  }
  async playAudio(model:MessageModel):Promise<void>{await this.platform.playAudio?.(model)}
  async openFile(model:MessageModel):Promise<void>{await this.platform.openFile?.(model)}
  async openLocation(model:MessageModel):Promise<void>{await this.platform.openLocation?.(model)}
  async openLink(url:string):Promise<void>{await this.platform.openLink?.(url)}
  async saveMedia(model:MessageModel):Promise<boolean>{return await this.platform.saveMedia?.(model)??false}
  private async refreshGate(session: ChatSession): Promise<void> {
    const generation = this.lifetime
    const version = this.gateVersions.get(session.conversationId) ?? 0
    const target = this.target(session)
    if (!session.isGroup) {
      if (!ChatCore.sdk.friendService || !target) { session.inputAllowed = false; return }
      const check = await ChatCore.sdk.friendService.checkFriend([target])
      const blocked = await ChatCore.sdk.userService!.getBlockList()
      if (!this.alive(generation) || version !== (this.gateVersions.get(session.conversationId) ?? 0)) { return }
      session.blocked = blocked.includes(target)
      session.isFriend = Boolean(check[target]) && !session.blocked; session.inputAllowed = session.isFriend
      if (!session.inputAllowed) { session.panel = ComposerPanel.None; this.finishRecording(session, true).catch(() => {}) }
      if (session.isFriend) {
        const revision = this.friendIdentityRevision
        const friends = await ChatCore.sdk.friendService.getFriendByIds([target])
        if (this.alive(generation)) { this.applyFriendSnapshot(friends, revision, [target]) }
      }
      if (ChatCore.sdk.userService && !session.peer) {
        const revision = this.userIdentityRevision
        const users = await ChatCore.sdk.userService.getUserList([target])
        if (this.alive(generation)) { this.applyUsers(users, revision); session.peer = this.users.get(target) ?? session.peer }
      }
    } else if (ChatCore.sdk.teamService) {
      const previousTeam = session.team
      const team = await ChatCore.sdk.teamService.getTeamInfo(target, this.teamType(session))
      if (!this.alive(generation)) { return }
      // 读取期间收到的群资料事件优先，避免旧结果覆盖新禁言状态。
      if (session.team === previousTeam) { session.team = team; session.memberCount = team.memberCount }
      const members = await ChatCore.sdk.teamService.getTeamMemberListByIds(target, this.teamType(session), [this.accountId])
      if (!this.alive(generation)) { return }
      if (version === (this.gateVersions.get(session.conversationId) ?? 0)) {
        session.mineMember = members.find(member => member.accountId === this.accountId)
      }
      // 本人的更新/退群事件已直接写入，仍用最新的群与成员快照合并判断。
      this.groupGate(session)
    }
  }
  private async refreshReceipts(session: ChatSession): Promise<void> {
    const generation = this.lifetime
    if (!session.isGroup) {
      const receipt = await ChatCore.sdk.messageService!.getP2PMessageReceipt(session.conversationId)
      if (this.alive(generation)) { this.applyP2PReceipt(receipt) }
    } else { await this.loadTeamReceipts(session, session.messages) }
    if (!this.alive(generation)) { return }
    if (this.visible.has(session.conversationId)) { await this.markRead(session, session.messages.map((model: MessageModel): V2NIMMessage => model.message)) }
  }
  /** 本端发送、历史与多端同步共用真实SDK回执；查询期间的新通知优先。 */
  private async loadTeamReceipts(session: ChatSession, models: MessageModel[]): Promise<void> {
    const generation = this.lifetime
    const sent = models.filter((model: MessageModel): boolean => model.message.isSelf &&
      !!model.message.messageConfig?.readReceiptEnabled && model.message.sendingState === V2NIMMessageSendingState.V2NIM_MESSAGE_SENDING_STATE_SUCCEEDED)
    for (let offset = 0; offset < sent.length; offset += 50) {
      const batch = sent.slice(offset, offset + 50)
      const tickets: Map<string, number> = new Map<string, number>()
      batch.forEach((model: MessageModel): void => { tickets.set(model.message.messageClientId, this.receiptRequests.begin(model.message.messageClientId)) })
      const receipts = await ChatCore.sdk.messageService!.getTeamMessageReceipts(batch.map((model: MessageModel): V2NIMMessage => model.message))
      if (!this.alive(generation)) { return }
      receipts.forEach((receipt: V2NIMTeamMessageReadReceipt): void => {
        const model = session.find(receipt.messageClientId)
        const ticket = tickets.get(receipt.messageClientId)
        if (model && ticket !== undefined && this.receiptRequests.current(receipt.messageClientId, ticket)) { model.receipt = receipt }
      })
    }
  }
  private stopTyping(session: ChatSession): void {
    if (!ChatCore.sdk.notificationService || !this.lastTyping.has(session.conversationId)) { return }
    this.lastTyping.delete(session.conversationId)
    ChatCore.sdk.notificationService.sendCustomNotification(session.conversationId, JSON.stringify({ typing: 0 }), { notificationConfig: { offlineEnabled: false, unreadEnabled: false }, pushConfig: { pushEnabled: false, pushNickEnabled: false, pushContent: '', pushPayload: '', forcePush: false, forcePushContent: '', forcePushAccountIds: [] }, routeConfig: { routeEnabled: false, routeEnvironment: '' } }).catch(() => {})
  }
  private recallKey(refer: V2NIMMessageRefer): string { return `${refer.conversationId}:${refer.messageClientId}` }
  private invalidateRecall(refer: V2NIMMessageRefer): void {
    this.recalledSources.add(this.recallKey(refer))
    const id = refer.messageClientId
    this.sessions.forEach((session: ChatSession): void => {
      if (session.conversationId !== refer.conversationId) { return }
      const visit = (model: MessageModel): void => {
        if (model.reply?.message.messageClientId === id) { model.reply = undefined; model.replyMissing = true }
        model.mergeMessages.forEach(visit)
      }
      session.messages.forEach(visit); session.media.forEach(visit); session.files.forEach(visit); session.searchResults.forEach(visit)
      if (session.reply?.message.messageClientId === id) { session.reply = undefined }
      session.selectedIds = session.selectedIds.filter(selected => selected !== id)
      if (session.activeMessage?.message.messageClientId === id) { session.closeMenu() }
    })
  }
  /** 与旧nimkit一致：SDK撤回删除原消息后，插入独立本地提示，不发送到网络。 */
  private persistRecall(refer: V2NIMMessageRefer, model?: MessageModel, actor: string = ''): Promise<V2NIMMessage | undefined> {
    const key = this.recallKey(refer)
    const existing = this.recallWrites.get(key)
    if (existing) { return existing }
    const generation = this.lifetime
    const sender = actor || refer.senderId
    const original = sender === this.accountId && refer.senderId === this.accountId ? model?.originalText ?? '' : ''
    const pending: Promise<V2NIMMessage | undefined> = Promise.resolve().then(async (): Promise<V2NIMMessage | undefined> => {
      if (!this.alive(generation)) { return undefined }
      const title = sender === this.accountId ? $r('app.string.os_msg_you_recalled') : $r('app.string.os_msg_recalled')
      const text = this.context?.resourceManager.getStringSync(title.id) ?? ''
      const notice = ChatCore.sdk.messageCreator.createTextMessage(text)
      notice.messageConfig = { unreadEnabled: false, readReceiptEnabled: false }
      const extension: RevokePayload = { revoke_message_local: true, revoke_message_client_id: refer.messageClientId, originalText: original }
      notice.localExtension = JSON.stringify(extension)
      const saved = await ChatCore.sdk.messageService!.insertMessageToLocal(notice, refer.conversationId, sender, refer.createTime + 10)
      if (!this.alive(generation)) { return undefined }
      const session = this.sessions.get(refer.conversationId)
      if (session) {
        session.messages = session.messages.filter(item => item.message.messageClientId !== refer.messageClientId)
        session.media = session.media.filter(item => item.message.messageClientId !== refer.messageClientId)
        session.files = session.files.filter(item => item.message.messageClientId !== refer.messageClientId)
        session.searchResults = session.searchResults.filter(item => item.message.messageClientId !== refer.messageClientId)
        session.upsert(this.wrap([saved]))
      }
      return saved
    }).catch((): undefined => {
      if (this.recallWrites.get(key) === pending) { this.recallWrites.delete(key) }
      if (this.alive(generation)) { const session = this.sessions.get(refer.conversationId); if (session) { session.actionFailed = true } }
      return undefined
    })
    this.recallWrites.set(key, pending)
    return pending
  }

  private async localSearchPage(session: ChatSession, types: V2NIMMessageType[], keyword: string,
    pageToken: string): Promise<LocalSearchPage> {
    const generation = this.lifetime
    const params: V2NIMMessageSearchExParams = { conversationId: session.conversationId, limit: 100,
      messageTypes: types, keywordList: keyword ? [keyword] : undefined, pageToken: pageToken,
      searchTypes: V2NIMMessageSearchType.V2NIM_MESSAGE_SEARCH_TYPE_TEXT_RECOGNITION }
    const page = await ChatCore.sdk.messageService!.searchLocalMessages(params)
    if (!this.alive(generation)) { return { messages: [], nextPageToken: '', hasMore: false } }
    const messages: V2NIMMessage[] = []
    page.items.forEach((item: V2NIMMessageSearchItem): void => { if (item.conversationId === session.conversationId) { messages.push(...item.messages) } })
    const unique: Map<string, V2NIMMessage> = new Map<string, V2NIMMessage>()
    messages.forEach((message: V2NIMMessage): void => { unique.set(message.messageClientId, message) })
    const nextPageToken = page.hasMore ? (page.nextPageToken ?? '') : ''
    if (page.hasMore && (!nextPageToken || nextPageToken === pageToken)) { throw new Error('Local message cursor did not advance') }
    return { messages: Array.from(unique.values()).sort((first: V2NIMMessage, second: V2NIMMessage): number => second.createTime - first.createTime),
      nextPageToken: nextPageToken, hasMore: page.hasMore }
  }

  private messageSummary(message: V2NIMMessage): string {
    if (message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_TEXT) { return message.text ?? '' }
    const model = new MessageModel(message)
    if (model.multiLine) { return model.copyText }
    const resource = model.merge ? $r('app.string.os_msg_chat_history') :
      message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_IMAGE ? $r('app.string.os_msg_photo') :
      message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_VIDEO ? $r('app.string.os_msg_video') :
      message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_AUDIO ? $r('app.string.os_msg_voice') :
      message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_LOCATION ? $r('app.string.os_msg_location') :
      message.messageType === V2NIMMessageType.V2NIM_MESSAGE_TYPE_CALL ? $r('app.string.os_msg_voice_call') : $r('app.string.os_msg_file')
    return '[' + (this.context?.resourceManager.getStringSync(resource.id) ?? '') + ']'
  }


}
