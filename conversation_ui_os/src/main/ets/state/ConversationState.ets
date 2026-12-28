import { V2NIMConversation, V2NIMLocalConversation, V2NIMConversationType,
  V2NIMP2PMessageMuteMode, V2NIMTeamMessageMuteMode, V2NIMTeamType, V2NIMTeam } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { conversationSummary } from '../model/ConversationSummary'
import { ConversationModel } from '../model/ConversationModel'
import { SdkConversation, mergeConversations, removeConversations } from '../model/ConversationUpdates'

@ObservedV2
export class ConversationState {
  private static sharedInstance?: ConversationState
  static get shared(): ConversationState {
    if (!ConversationState.sharedInstance) { ConversationState.sharedInstance = new ConversationState() }
    return ConversationState.sharedInstance
  }
  @Trace items: ConversationModel[] = []
  @Trace loading: boolean = false
  @Trace failed: boolean = false
  @Trace searchText: string = ''
  @Trace unreadCount: number = 0
  private offset: number = 0
  private finished: boolean = false
  private attached: boolean = false
  private generation: number = 0
  private accountId: string = ''
  private replaceNextPage: boolean = false
  private liveUpdates: Map<string, SdkConversation> = new Map()
  private liveDeleted: Set<string> = new Set()
  private unreadRequest: number = 0
  private teamAvatarRequest: number = 0
  private teamAvatarLoading: boolean = false
  private conversationRevisions: Map<string, number> = new Map()

  private group(item: SdkConversation): boolean {
    return item.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_TEAM ||
      item.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM
  }

  private revise(id: string): number {
    const revision = (this.conversationRevisions.get(id) ?? 0) + 1
    this.conversationRevisions.set(id, revision)
    return revision
  }

  /** 沿旧列表只接纳自己所在的有效群；查询失败不等于已退群。 */
  private async checkedConversations(items: SdkConversation[], generation: number): Promise<SdkConversation[]> {
    const sdk = ChatCore.sdk
    const available = await Promise.all(items.map(async (item: SdkConversation): Promise<boolean> => {
      if (!this.group(item)) { return true }
      const revision = this.conversationRevisions.get(item.conversationId) ?? 0
      const current = (): boolean => this.attached && generation === this.generation && ChatCore.sdk === sdk &&
        revision === (this.conversationRevisions.get(item.conversationId) ?? 0)
      try {
        const team = await ChatCore.sdk.teamService?.getTeamInfo(
          ChatCore.sdk.conversationIdUtil.parseConversationTargetId(item.conversationId),
          item.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM ?
            V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER : V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL)
        return current() && team?.isValidTeam !== false
      } catch (_) { return current() }
    }))
    return items.filter((_item: SdkConversation, index: number): boolean => available[index])
  }

  @Computed
  get visible(): ConversationModel[] {
    const term = this.searchText.toLowerCase()
    return this.items.filter((model: ConversationModel) => {
      const item = model.conversation
      return term.length === 0 || (item.name ?? '').toLowerCase().includes(term) ||
        this.summaryText(item).toLowerCase().includes(term)
    })
  }

  private summaryText(item: SdkConversation): string {
    const text = conversationSummary(item.lastMessage)
    if (typeof text === 'string') { return text }
    try { return getContext().resourceManager.getStringSync(text.id) } catch (error) { return '' }
  }

  setSearch(value: string): void {
    this.searchText = value
    if (value.length > 0) { this.loadMore() }
  }

  private apply(incoming: SdkConversation[]): void {
    const entities = mergeConversations(this.items.map((item: ConversationModel) => item.conversation), incoming)
    this.replaceItems(entities)
  }

  private replaceItems(entities: SdkConversation[]): void {
    const existing: Map<string, ConversationModel> = new Map()
    this.items.forEach((model: ConversationModel) => existing.set(model.conversation.conversationId, model))
    this.items = entities.map((item: SdkConversation) => {
      const model = existing.get(item.conversationId)
      if (model) { model.conversation = item; return model }
      return new ConversationModel(item)
    })
  }

  attach(): void {
    const accountId = ChatCore.sdk.loginService.getLoginUser() ?? ''
    if (this.attached && this.accountId === accountId) { return }
    this.detach()
    this.accountId = accountId
    this.attached = true
    ChatCore.sdk.teamService?.on('onTeamDismissed', this.onTeamRemoved)
    ChatCore.sdk.teamService?.on('onTeamLeft', this.onTeamRemoved)
    if (ChatCore.localConversation) {
      ChatCore.sdk.localConversationService?.on('onConversationChanged', this.onChanged)
      ChatCore.sdk.localConversationService?.on('onConversationCreated', this.onCreated)
      ChatCore.sdk.localConversationService?.on('onConversationDeleted', this.onDeleted)
      ChatCore.sdk.localConversationService?.on('onTotalUnreadCountChanged', this.onUnread)
      ChatCore.sdk.localConversationService?.on('onSyncFinished', this.onSyncFinished)
      ChatCore.sdk.localConversationService?.on('onSyncFailed', this.onSyncFailed)
    } else {
      ChatCore.sdk.conversationService?.on('onConversationChanged', this.onChanged)
      ChatCore.sdk.conversationService?.on('onConversationCreated', this.onCreated)
      ChatCore.sdk.conversationService?.on('onConversationDeleted', this.onDeleted)
      ChatCore.sdk.conversationService?.on('onTotalUnreadCountChanged', this.onUnread)
      ChatCore.sdk.conversationService?.on('onSyncFinished', this.onSyncFinished)
      ChatCore.sdk.conversationService?.on('onSyncFailed', this.onSyncFailed)
    }
    this.refresh()
  }

  detach(): void {
    if (this.attached) {
      ChatCore.sdk.teamService?.off('onTeamDismissed', this.onTeamRemoved)
      ChatCore.sdk.teamService?.off('onTeamLeft', this.onTeamRemoved)
      if (ChatCore.localConversation) {
        ChatCore.sdk.localConversationService?.off('onConversationChanged', this.onChanged)
        ChatCore.sdk.localConversationService?.off('onConversationCreated', this.onCreated)
        ChatCore.sdk.localConversationService?.off('onConversationDeleted', this.onDeleted)
        ChatCore.sdk.localConversationService?.off('onTotalUnreadCountChanged', this.onUnread)
        ChatCore.sdk.localConversationService?.off('onSyncFinished', this.onSyncFinished)
        ChatCore.sdk.localConversationService?.off('onSyncFailed', this.onSyncFailed)
      } else {
        ChatCore.sdk.conversationService?.off('onConversationChanged', this.onChanged)
        ChatCore.sdk.conversationService?.off('onConversationCreated', this.onCreated)
        ChatCore.sdk.conversationService?.off('onConversationDeleted', this.onDeleted)
        ChatCore.sdk.conversationService?.off('onTotalUnreadCountChanged', this.onUnread)
        ChatCore.sdk.conversationService?.off('onSyncFinished', this.onSyncFinished)
        ChatCore.sdk.conversationService?.off('onSyncFailed', this.onSyncFailed)
      }
    }
    this.attached = false
    this.teamAvatarRequest++
    this.teamAvatarLoading = false
    this.generation++
    this.liveUpdates.clear()
    this.liveDeleted.clear()
    this.conversationRevisions.clear()
    this.items = []
    this.offset = 0
    this.finished = false
    this.loading = false
    this.unreadCount = 0
  }

  /** 返回列表时只重读已加载群会话，SDK 补全最新头像；不重置分页与 UI 状态。 */
  async refreshTeamAvatars(): Promise<void> {
    if (!this.attached || this.teamAvatarLoading || !this.accountId) { return }
    const sdk = ChatCore.sdk
    const account = this.accountId
    if (sdk.loginService.getLoginUser() !== account) { return }
    const generation = this.generation
    const request = ++this.teamAvatarRequest
    const groups = this.items.filter((model: ConversationModel): boolean =>
      model.conversation.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_TEAM ||
      model.conversation.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM)
    this.teamAvatarLoading = true
    try {
      for (let offset = 0; offset < groups.length; offset += 50) {
        const batch = groups.slice(offset, offset + 50)
        const previous = batch.map((model: ConversationModel): SdkConversation => model.conversation)
        const ids = previous.map((item: SdkConversation): string => item.conversationId)
        const fresh: SdkConversation[] | undefined = ChatCore.localConversation ?
          await sdk.localConversationService?.getConversationListByIds(ids) : await sdk.conversationService?.getConversationListByIds(ids)
        if (!this.attached || generation !== this.generation || request !== this.teamAvatarRequest || ChatCore.sdk !== sdk ||
          account !== this.accountId || account !== sdk.loginService.getLoginUser()) { return }
        fresh?.forEach((item: SdkConversation): void => {
          const index = ids.indexOf(item.conversationId)
          if (index >= 0 && this.items.includes(batch[index]) && batch[index].conversation === previous[index]) {
            batch[index].conversation = item
          }
        })
      }
    } catch (_) {} // 保留当前列表，下次显示时重试。
    finally { if (request === this.teamAvatarRequest) { this.teamAvatarLoading = false } }
  }

  async refresh(): Promise<void> {
    this.generation++
    this.offset = 0
    this.finished = false
    this.replaceNextPage = true
    this.loading = false
    await this.loadMore()
  }

  async loadMore(): Promise<void> {
    if (this.loading || this.finished || !this.attached) { return }
    const generation = this.generation
    this.loading = true
    this.failed = false
    this.liveUpdates.clear()
    this.liveDeleted.clear()
    const replace = this.replaceNextPage
    try {
      const result = ChatCore.localConversation ?
        await ChatCore.sdk.localConversationService?.getConversationList(this.offset, 50) :
        await ChatCore.sdk.conversationService?.getConversationList(this.offset, 50)
      if (generation !== this.generation || !this.attached) { return }
      if (!result) { throw new Error('Conversation service unavailable') }
      if (result.offset === this.offset && !result.finished) { throw new Error('Conversation cursor did not advance') }
      // 群资料查询不阻挡同页单聊首屏；分页游标仍只消费SDK的原始结果。
      this.apply(removeConversations(mergeConversations(result.conversationList.filter(
        (item: SdkConversation): boolean => !this.group(item)), Array.from(this.liveUpdates.values())),
        Array.from(this.liveDeleted)))
      const checked = await this.checkedConversations(result.conversationList, generation)
      if (generation !== this.generation || !this.attached) { return }
      const baseline: SdkConversation[] = replace ? [] : removeConversations(
        this.items.map((item: ConversationModel) => item.conversation),
        result.conversationList.map((item: SdkConversation): string => item.conversationId))
      const merged = mergeConversations(baseline, checked)
      this.replaceItems(removeConversations(mergeConversations(merged, Array.from(this.liveUpdates.values())),
        Array.from(this.liveDeleted)))
      this.replaceNextPage = false
      this.offset = result.offset
      this.finished = result.finished
      await this.refreshUnread()
    } catch (error) {
      if (generation === this.generation) { this.failed = true }
    } finally { if (generation === this.generation) { this.loading = false } }
    if (generation === this.generation && !this.failed && !this.finished &&
      (this.searchText.length > 0 || this.visible.length === 0)) { this.loadMore() }
  }

  private async refreshUnread(): Promise<void> {
    const generation = this.generation
    const request = ++this.unreadRequest
    try {
      const count = ChatCore.localConversation ?
        await ChatCore.sdk.localConversationService?.getUnreadCountByFilter({ ignoreMuted: true }) :
        await ChatCore.sdk.conversationService?.getUnreadCountByFilter({ ignoreMuted: true })
      if (generation === this.generation && request === this.unreadRequest && count !== undefined) { this.unreadCount = count }
    } catch (error) { console.warn('NovaChat unread query failed') }
  }

  async pin(model: ConversationModel): Promise<void> {
    this.requireConversationService()
    if (ChatCore.localConversation) {
      await ChatCore.sdk.localConversationService?.stickTopConversation(model.conversation.conversationId,
        !model.conversation.stickTop)
    } else {
      await ChatCore.sdk.conversationService?.stickTopConversation(model.conversation.conversationId,
        !model.conversation.stickTop)
    }
  }

  async remove(model: ConversationModel): Promise<void> {
    this.requireConversationService()
    if (ChatCore.localConversation) {
      await ChatCore.sdk.localConversationService?.deleteConversation(model.conversation.conversationId)
    } else {
      await ChatCore.sdk.conversationService?.deleteConversation(model.conversation.conversationId)
    }
  }

  async mute(model: ConversationModel): Promise<void> {
    if (!ChatCore.sdk.settingService) { throw new Error('Settings service unavailable') }
    const item = model.conversation
    const id = ChatCore.sdk.conversationIdUtil.parseConversationTargetId(item.conversationId)
    if (item.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P) {
      await ChatCore.sdk.settingService?.setP2PMessageMuteMode(id, item.mute ?
        V2NIMP2PMessageMuteMode.V2NIM_P2P_MESSAGE_MUTE_MODE_OFF : V2NIMP2PMessageMuteMode.V2NIM_P2P_MESSAGE_MUTE_MODE_ON)
    } else {
      await ChatCore.sdk.settingService?.setTeamMessageMuteMode(id,
        item.type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM ?
          V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER : V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL,
        item.mute ? V2NIMTeamMessageMuteMode.V2NIM_TEAM_MESSAGE_MUTE_MODE_OFF :
          V2NIMTeamMessageMuteMode.V2NIM_TEAM_MESSAGE_MUTE_MODE_ON)
    }
  }

  private requireConversationService(): void {
    if (ChatCore.localConversation ? !ChatCore.sdk.localConversationService : !ChatCore.sdk.conversationService) {
      throw new Error('Conversation service unavailable')
    }
  }

  private onSyncFailed = (): void => { this.failed = true }
  private commitUpdates(items: SdkConversation[]): void {
    if (this.loading) {
      items.forEach((item: SdkConversation) => {
        this.liveUpdates.set(item.conversationId, item)
        this.liveDeleted.delete(item.conversationId)
      })
    }
    this.apply(items)
    this.refreshUnread()
  }
  private onChanged = (items: SdkConversation[]): void => {
    const generation = this.generation
    const sdk = ChatCore.sdk
    const regular = items.filter((item: SdkConversation): boolean => !this.group(item))
    regular.forEach((item: SdkConversation): void => { this.revise(item.conversationId) })
    if (regular.length > 0) { this.commitUpdates(regular) }
    items.filter((item: SdkConversation): boolean => this.group(item)).forEach((item: SdkConversation): void => {
      const revision = this.revise(item.conversationId)
      this.checkedConversations([item], generation).then((checked: SdkConversation[]): void => {
        if (!this.attached || generation !== this.generation || ChatCore.sdk !== sdk ||
          revision !== this.conversationRevisions.get(item.conversationId)) { return }
        if (checked.length > 0) { this.commitUpdates(checked) }
        else { this.onDeleted([item.conversationId]) }
      })
    })
  }
  private onCreated = (item: SdkConversation): void => { this.onChanged([item]) }
  private onDeleted = (ids: string[]): void => {
    ids.forEach((id: string): void => { this.revise(id) })
    if (this.loading) {
      ids.forEach((id: string) => { this.liveDeleted.add(id); this.liveUpdates.delete(id) })
    }
    const deleted: Set<string> = new Set(ids)
    this.items = this.items.filter((item: ConversationModel) => !deleted.has(item.conversation.conversationId))
    this.refreshUnread()
  }
  private onTeamRemoved = (team: V2NIMTeam): void => { this.removeTeamConversation(team) }
  private async removeTeamConversation(team: V2NIMTeam): Promise<void> {
    if (!this.attached || this.accountId !== ChatCore.sdk.loginService.getLoginUser()) { return }
    const generation = this.generation
    const id = team.teamType === V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER ?
      ChatCore.sdk.conversationIdUtil.superTeamConversationId(team.teamId) :
      ChatCore.sdk.conversationIdUtil.teamConversationId(team.teamId)
    const revision = this.revise(id)
    try {
      this.requireConversationService()
      // 与旧nimkit一致：删除会话，SDK默认不清历史；失败不提前删除本地行。
      if (ChatCore.localConversation) { await ChatCore.sdk.localConversationService?.deleteConversation(id) }
      else { await ChatCore.sdk.conversationService?.deleteConversation(id) }
      if (this.attached && generation === this.generation && revision === this.conversationRevisions.get(id)) {
        this.onDeleted([id])
      }
    } catch (_) { console.warn('NovaChat removed-team conversation deletion failed') }
  }
  private onUnread = (_count: number): void => { this.refreshUnread() }
  private onSyncFinished = (): void => { this.refresh() }
}
