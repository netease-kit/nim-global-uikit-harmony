import { V2NIMConversation, V2NIMLocalConversation, V2NIMFriend, V2NIMUser, V2NIMTeamMessageReadReceiptDetail, V2NIMTeam, V2NIMTeamMember } from '@nimsdk/base'
import { MessageModel } from '../model/MessageModel'
import { MentionRange, reconcileMentions, canMentionAll } from '../logic/MentionRanges'
import { canReply } from '../logic/MessagePolicy'
import { toggleSelection } from '../logic/MessagePolicy'
import { osDisplayName, osDisplayAvatar, osAvatarName } from '@nimkit-overseas/chat_core_os'

interface MentionTeamExtension { yxAllowAt?: string; im_ui_kit_group?: boolean }

export enum ComposerPanel { None, Attachments, Emoji, Voice }
export enum ForwardMode { Normal = 'normal', Merge = 'merge', NewChat = 'new_chat' }
export class ForwardRouteParams {
  conversationId: string
  messageClientIds: string[]
  mode: ForwardMode
  constructor(conversationId: string = '', messageClientIds: string[] = [], mode: ForwardMode = ForwardMode.NewChat) {
    this.conversationId = conversationId; this.messageClientIds = messageClientIds; this.mode = mode
  }
}

/** 单个会话的数据和当前页面UI状态。SDK请求由MessageState具名方法完成。 */
@ObservedV2
export class ChatSession {
  readonly conversationId: string
  @Trace conversation?: V2NIMConversation | V2NIMLocalConversation
  @Trace friend?: V2NIMFriend
  @Trace peer?: V2NIMUser
  @Trace messages: MessageModel[] = []
  @Trace loading: boolean = false
  @Trace failed: boolean = false
  @Trace hasMore: boolean = false
  @Trace isGroup: boolean = false
  @Trace isFriend: boolean = false
  @Trace online: boolean = false
  @Trace typing: boolean = false
  @Trace typingName: string = ''
  @Trace memberCount: number = 0
  @Trace inputAllowed: boolean = false
  @Trace blocked: boolean = false
  @Trace lastReadTime: number = 0
  @Trace unreadCount: number = 0
  @Trace unreadLocating: boolean = false
  /** 入页读取旧边界前，不能因onShown或接收事件清掉已读时间。 */
  readBoundaryReady: boolean = false
  @Trace draft: string = ''
  draftRevision: number = 0
  @Trace reply?: MessageModel
  @Trace panel: ComposerPanel = ComposerPanel.None
  @Trace mentionUsers: V2NIMUser[] = []
  @Trace mentions: MentionRange[] = []
  @Trace cursorPosition: number = 0
  @Trace team?: V2NIMTeam
  @Trace mineMember?: V2NIMTeamMember
  @Trace recordingHeld: boolean = false
  @Trace recording: boolean = false
  @Trace recordingSeconds: number = 0
  @Trace recordingLevel: number = 0
  @Trace recordingWaveform: number[] = []
  @Trace recordingCancel: boolean = false
  @Trace sending: boolean = false
  @Trace actionFailed: boolean = false
  @Trace selectedIds: string[] = []
  @Trace selecting: boolean = false
  @Trace activeMessage?: MessageModel
  @Trace reactionExpanded: boolean = false
  @Trace searchText: string = ''
  @Trace searchResults: MessageModel[] = []
  @Trace searchLoading: boolean = false
  @Trace searchFailed: boolean = false
  @Trace searchHasMore: boolean = false
  @Trace searchLoadingMore: boolean = false
  @Trace media: MessageModel[] = []
  @Trace files: MessageModel[] = []
  @Trace mediaHasMore: boolean = false
  @Trace mediaLoadingMore: boolean = false
  @Trace filesHasMore: boolean = false
  @Trace filesLoadingMore: boolean = false
  @Trace localSearchLoading: boolean = false
  @Trace localSearchFailed: boolean = false
  searchNextPageToken: string = ''
  mediaNextPageToken: string = ''
  filesNextPageToken: string = ''
  @Trace p2pRead: boolean = false
  @Trace receiptDetail?: V2NIMTeamMessageReadReceiptDetail
  @Trace receiptLoading: boolean = false
  @Trace receiptFailed: boolean = false
  @Trace receiptUsers: V2NIMUser[] = []
  @Trace receiptMembers: V2NIMTeamMember[] = []
  @Trace anchorId: string = ''
  @Trace anchorRevision: number = 0
  constructor(conversationId: string) { this.conversationId = conversationId }
  get mentionedIds(): string[] { return this.mentions.filter((item: MentionRange): boolean => !item.all).map((item: MentionRange): string => item.accountId) }
  get mentionAll(): boolean { return this.mentions.some((item: MentionRange): boolean => item.all) }
  get groupMuted(): boolean {
    if (!this.isGroup || !this.team || this.team.isValidTeam === false || !this.mineMember || !this.mineMember.inTeam) { return false }
    return this.mineMember.chatBanned || this.team.chatBannedMode === 3 ||
      (this.team.chatBannedMode === 1 && this.mineMember.memberRole === 0)
  }
  get canMentionEveryone(): boolean {
    if (!this.team || !this.mineMember) { return false }
    try {
      const ext = JSON.parse(this.team.serverExtension || '{}') as MentionTeamExtension
      return canMentionAll(ext.im_ui_kit_group === true, ext.yxAllowAt, this.mineMember.memberRole)
    } catch (error) { return this.mineMember.memberRole === 1 || this.mineMember.memberRole === 2 }
  }
  get mentionStart(): number {
    if (this.cursorPosition <= 0) { return -1 }
    const cursor = Math.min(this.cursorPosition, this.draft.length)
    const start = this.draft.lastIndexOf('@', cursor - 1)
    if (start < 0 || /[\s@]/.test(this.draft.slice(start + 1, cursor))) { return -1 }
    if (this.mentions.some((item: MentionRange): boolean => start >= item.start && start < item.end)) { return -1 }
    return start
  }
  get mentionQuery(): string { return this.mentionStart < 0 ? '' : this.draft.slice(this.mentionStart + 1, this.cursorPosition) }
  updateDraft(value: string): void {
    if (!this.inputAllowed) { return }
    if (this.cursorPosition > value.length) { this.cursorPosition = value.length }
    if (this.draft !== value) { this.draftRevision++ }
    this.mentions = reconcileMentions(this.draft, value, this.mentions)
    this.draft = value
  }
  /** 输入仅属于本次聊天页；清理不受发送权限限制，也让旧发送完成失去草稿所有权。 */
  resetInput(): void {
    this.draftRevision++
    this.draft = ''
    this.mentions = []
    this.cursorPosition = 0
    this.reply = undefined
    this.panel = ComposerPanel.None
  }
  insertMention(accountId: string, name: string, all: boolean = false): void {
    if (!this.inputAllowed || (all && !this.canMentionEveryone)) { return }
    const start = this.mentionStart
    if (start < 0) { return }
    const token = `@${name} `
    const end = Math.min(this.cursorPosition, this.draft.length)
    const next = this.draft.slice(0, start) + token + this.draft.slice(end)
    this.mentions = reconcileMentions(this.draft, next, this.mentions).concat(new MentionRange(start, start + token.length, accountId, token, all))
    this.draftRevision++
    this.draft = next; this.cursorPosition = start + token.length
  }
  get title(): string {
    if (this.isGroup) { return this.team?.name || this.conversation?.name || this.conversationId }
    return osDisplayName(this.peer?.accountId ?? this.conversationId, this.peer, this.friend)
  }
  get avatar(): string {
    if (this.isGroup) { return this.team?.avatar ?? this.conversation?.avatar ?? '' }
    return this.peer || this.friend?.userProfile ? osDisplayAvatar(this.peer, this.friend) : this.conversation?.avatar ?? ''
  }
  get avatarName(): string {
    return this.isGroup ? this.title : osAvatarName(this.peer?.accountId ?? this.friend?.accountId ?? this.conversationId,
      this.peer, this.friend)
  }
  get selected(): MessageModel[] {
    return this.messages.filter((item: MessageModel): boolean => this.selectedIds.includes(item.message.messageClientId))
  }
  find(id: string): MessageModel | undefined {
    const direct = this.findNested(this.messages, id)
    return direct ||
      this.media.find((item: MessageModel): boolean => item.message.messageClientId === id) ||
      this.files.find((item: MessageModel): boolean => item.message.messageClientId === id) ||
      this.searchResults.find((item: MessageModel): boolean => item.message.messageClientId === id)
  }
  private findNested(models: MessageModel[], id: string): MessageModel | undefined {
    for (const model of models) {
      if (model.message.messageClientId === id) { return model }
      const child = this.findNested(model.mergeMessages, id)
      if (child) { return child }
    }
    return undefined
  }
  toggleSelected(model: MessageModel): void {
    if (!model.selectable) { return }
    this.selectedIds = toggleSelection(this.selectedIds, model.message.messageClientId, 100)
  }
  startSelection(model: MessageModel): void {
    if (!model.selectable) { return }
    this.selecting = true; this.selectedIds = [model.message.messageClientId]; this.closeMenu()
  }
  endSelection(): void { this.selecting = false; this.selectedIds = [] }
  openMenu(model: MessageModel, expanded: boolean = false): void {
    if (this.selecting || model.recalled) { return }
    this.activeMessage = model; this.reactionExpanded = expanded; this.panel = ComposerPanel.None
  }
  closeMenu(): void { this.activeMessage = undefined; this.reactionExpanded = false }
  quote(model: MessageModel): void {
    if (!this.inputAllowed || !canReply(model.message.messageType, model.recalled, model.message.sendingState)) { return }
    this.reply = model; this.closeMenu(); this.panel = ComposerPanel.None }
  locate(id: string): void { this.anchorId = id; this.anchorRevision++ }
  upsert(messages: MessageModel[]): void {
    const result = this.messages.slice()
    messages.forEach((model: MessageModel): void => {
      const index = result.findIndex((item: MessageModel): boolean =>
        item.message.messageClientId === model.message.messageClientId)
      if (index >= 0) { result[index] = model } else { result.push(model) }
    })
    this.messages = result.sort((a: MessageModel, b: MessageModel): number => a.message.createTime - b.message.createTime)
  }
}
