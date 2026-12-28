import { V2NIMError, V2NIMErrorCode, V2NIMConversation, V2NIMLocalConversation, V2NIMTeamMessageMuteMode, V2NIMTeamType } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { teamConversationId } from './TeamConversationId'

/** 仅群资料页使用的现有会话设置投影；直接保留SDK实体，不建立业务DTO或缓存。 */
@ObservedV2
export class TeamConversationSettings {
  @Trace conversation: V2NIMConversation | V2NIMLocalConversation | undefined = undefined
  @Trace muteMode: V2NIMTeamMessageMuteMode | undefined = undefined
  @Trace busy: boolean = false
  @Trace failed: boolean = false
  // 只覆盖页面显示，不改写或复制SDK实体；SDK确认目标后再移除覆盖。
  @Trace private pinnedTarget: boolean | undefined = undefined
  @Trace private notificationTarget: boolean | undefined = undefined
  @Computed get pinned(): boolean { return this.pinnedTarget ?? this.conversation?.stickTop ?? false }
  @Computed get notifications(): boolean {
    return this.notificationTarget ?? (this.muteMode === V2NIMTeamMessageMuteMode.V2NIM_TEAM_MESSAGE_MUTE_MODE_OFF)
  }
  private attached: boolean = false
  private sessionValid: () => boolean = () => false
  private unsubscribe: () => void = () => {}
  private accountId: string = ''
  private conversationId: string = ''
  private teamId: string = ''
  private teamType: V2NIMTeamType = V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL
  private localMode: boolean = false
  private generation: number = 0
  private conversationRevision: number = 0
  private muteRevision: number = 0

  private current(generation: number): boolean {
    try { return this.attached && generation === this.generation && this.accountId.length > 0 &&
      this.sessionValid() && ChatCore.sdk.loginService.getLoginUser() === this.accountId }
    catch (_) { return false }
  }
  attach(teamId: string, teamType: V2NIMTeamType): void {
    this.detach()
    const identity = ChatCore.sdk
    this.sessionValid = () => ChatCore.sdk === identity
    this.teamId = teamId
    this.teamType = teamType
    this.accountId = ChatCore.sdk.loginService.getLoginUser() ?? ''
    if (!teamId || !this.accountId) { return }
    this.localMode = ChatCore.localConversation
    this.conversationId = teamConversationId(teamId, teamType)
    this.attached = true
    const generation = this.generation
    const changed = (items: V2NIMConversation[]): void => { if (this.current(generation)) { this.onChanged(items) } }
    const localChanged = (items: V2NIMLocalConversation[]): void => { if (this.current(generation)) { this.onLocalChanged(items) } }
    const created = (item: V2NIMConversation): void => { if (this.current(generation)) { this.applyConversation(item.conversationId === this.conversationId ? item : undefined) } }
    const localCreated = (item: V2NIMLocalConversation): void => { if (this.current(generation)) { this.applyConversation(item.conversationId === this.conversationId ? item : undefined) } }
    const deleted = (ids: string[]): void => {
      if (this.current(generation) && ids.includes(this.conversationId)) { this.conversationRevision++; this.conversation = undefined; this.pinnedTarget = undefined }
    }
    const muteChanged = (id: string, type: V2NIMTeamType, mode: V2NIMTeamMessageMuteMode): void => {
      if (this.current(generation)) { this.onMuteChanged(id, type, mode) }
    }
    if (this.localMode) {
      ChatCore.sdk.localConversationService?.on('onConversationChanged', localChanged)
      ChatCore.sdk.localConversationService?.on('onConversationCreated', localCreated)
      ChatCore.sdk.localConversationService?.on('onConversationDeleted', deleted)
    } else {
      ChatCore.sdk.conversationService?.on('onConversationChanged', changed)
      ChatCore.sdk.conversationService?.on('onConversationCreated', created)
      ChatCore.sdk.conversationService?.on('onConversationDeleted', deleted)
    }
    ChatCore.sdk.settingService?.on('onTeamMessageMuteModeChanged', muteChanged)
    const localMode = this.localMode
    this.unsubscribe = () => {
      if (localMode) {
        identity.localConversationService?.off('onConversationChanged', localChanged)
        identity.localConversationService?.off('onConversationCreated', localCreated)
        identity.localConversationService?.off('onConversationDeleted', deleted)
      } else {
        identity.conversationService?.off('onConversationChanged', changed)
        identity.conversationService?.off('onConversationCreated', created)
        identity.conversationService?.off('onConversationDeleted', deleted)
      }
      identity.settingService?.off('onTeamMessageMuteModeChanged', muteChanged)
    }
    this.refresh()
  }
  detach(): void {
    if (this.attached) { this.unsubscribe() }
    this.attached = false
    this.unsubscribe = () => {}
    this.sessionValid = () => false
    this.generation++
    this.conversation = undefined
    this.muteMode = undefined
    this.busy = false
    this.failed = false
    this.pinnedTarget = undefined
    this.notificationTarget = undefined
  }
  private onChanged = (items: V2NIMConversation[]): void => { this.applyConversation(items.find(item => item.conversationId === this.conversationId)) }
  private onLocalChanged = (items: V2NIMLocalConversation[]): void => { this.applyConversation(items.find(item => item.conversationId === this.conversationId)) }
  private applyConversation(item: V2NIMConversation | V2NIMLocalConversation | undefined): void {
    if (item && this.current(this.generation)) {
      this.conversationRevision++
      this.conversation = item
      this.clearConfirmedTargets()
    }
  }
  private onMuteChanged = (teamId: string, teamType: V2NIMTeamType, mode: V2NIMTeamMessageMuteMode): void => {
    if (this.current(this.generation) && teamId === this.teamId && teamType === this.teamType) { this.muteRevision++; this.muteMode = mode; this.clearConfirmedTargets() }
  }
  private clearConfirmedTargets(): void {
    // 写入尚在途时，即使旧事件到达也不撤下用户刚选定的目标。
    if (this.busy) { return }
    if (this.pinnedTarget === this.conversation?.stickTop) { this.pinnedTarget = undefined }
    if (this.muteMode !== undefined && this.notificationTarget ===
      (this.muteMode === V2NIMTeamMessageMuteMode.V2NIM_TEAM_MESSAGE_MUTE_MODE_OFF)) { this.notificationTarget = undefined }
  }
  private async refresh(): Promise<void> {
    const generation = this.generation
    const conversationRevision = this.conversationRevision
    const muteRevision = this.muteRevision
    try {
      const item = this.localMode ? await ChatCore.sdk.localConversationService!.getConversation(this.conversationId) :
        await ChatCore.sdk.conversationService!.getConversation(this.conversationId)
      if (this.current(generation) && conversationRevision === this.conversationRevision) { this.conversation = item }
    } catch (caught) {
      if (this.current(generation) && conversationRevision === this.conversationRevision) {
        // 新群尚未创建会话是SDK的正式空态；不影响独立的群通知设置读取。
        if ((caught as V2NIMError)?.code === V2NIMErrorCode.V2NIM_ERROR_CODE_RESOURCE_NOT_EXIST) { this.conversation = undefined }
        else { this.failed = true }
      }
    }
    if (!this.current(generation)) { return }
    try {
      const mode = await ChatCore.sdk.settingService!.getTeamMessageMuteMode(this.teamId, this.teamType)
      if (this.current(generation) && muteRevision === this.muteRevision) { this.muteMode = mode }
    } catch (_) { if (this.current(generation) && muteRevision === this.muteRevision) { this.failed = true } }
  }
  async setPinned(value: boolean): Promise<void> {
    const generation = this.generation
    if (!this.current(generation) || this.busy || !this.conversation || this.pinned === value) { return }
    const previousTarget = this.pinned
    this.pinnedTarget = value
    this.conversationRevision++
    this.busy = true
    this.failed = false
    try {
      if (this.localMode) { await ChatCore.sdk.localConversationService!.stickTopConversation(this.conversationId, value) }
      else { await ChatCore.sdk.conversationService!.stickTopConversation(this.conversationId, value) }
      if (this.current(generation)) { await this.refresh() }
    } catch (_) {
      if (this.current(generation)) { this.pinnedTarget = previousTarget; this.failed = true }
    }
    finally { if (this.current(generation)) { this.busy = false; this.clearConfirmedTargets() } }
  }
  async setNotifications(value: boolean): Promise<void> {
    const generation = this.generation
    const mode = value ? V2NIMTeamMessageMuteMode.V2NIM_TEAM_MESSAGE_MUTE_MODE_OFF : V2NIMTeamMessageMuteMode.V2NIM_TEAM_MESSAGE_MUTE_MODE_ON
    if (!this.current(generation) || this.busy || this.muteMode === undefined || this.notifications === value) { return }
    const previousTarget = this.notifications
    this.notificationTarget = value
    this.muteRevision++
    this.busy = true
    this.failed = false
    try {
      await ChatCore.sdk.settingService!.setTeamMessageMuteMode(this.teamId, this.teamType, mode)
      if (this.current(generation)) { await this.refresh() }
    } catch (_) {
      if (this.current(generation)) { this.notificationTarget = previousTarget; this.failed = true }
    }
    finally { if (this.current(generation)) { this.busy = false; this.clearConfirmedTargets() } }
  }
}
