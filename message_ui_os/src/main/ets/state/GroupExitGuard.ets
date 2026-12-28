import { V2NIMConversationType, V2NIMTeam, V2NIMTeamType, V2NIMError, V2NIMErrorCode, V2NIMClearHistoryMode } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'

/** 当前聊天页的群失效确认；仅持有页面状态，所有群/成员事实直接读取SDK。 */
@ObservedV2
export class GroupExitGuard {
  @Trace warning: boolean = false
  @Trace busy: boolean = false
  private active: boolean = false
  private conversationId: string = ''
  private accountId: string = ''
  private generation: number = 0
  private query: number = 0
  private local: boolean = true

  private current(generation: number, query: number): boolean {
    return this.active && generation === this.generation && query === this.query &&
      this.accountId === ChatCore.sdk.loginService.getLoginUser()
  }
  private removed = (team: V2NIMTeam): void => {
    if (this.current(this.generation, this.query) && team.teamId === ChatCore.sdk.conversationIdUtil.parseConversationTargetId(this.conversationId)) {
      this.query++; this.warning = true
    }
  }
  private joined = (team: V2NIMTeam): void => {
    if (this.current(this.generation, this.query) && team.teamId === ChatCore.sdk.conversationIdUtil.parseConversationTargetId(this.conversationId)) {
      this.query++; this.warning = false
    }
  }

  async show(conversationId: string): Promise<void> {
    this.hide()
    const type = ChatCore.sdk.conversationIdUtil.parseConversationType(conversationId)
    if (type !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_TEAM &&
      type !== V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM) { return }
    this.accountId = ChatCore.sdk.loginService.getLoginUser() ?? ''
    if (!this.accountId) { return }
    this.conversationId = conversationId; this.local = ChatCore.localConversation; this.active = true
    ChatCore.sdk.teamService?.on('onTeamLeft', this.removed)
    ChatCore.sdk.teamService?.on('onTeamDismissed', this.removed)
    ChatCore.sdk.teamService?.on('onTeamJoined', this.joined)
    const generation = this.generation, query = ++this.query
    const teamId = ChatCore.sdk.conversationIdUtil.parseConversationTargetId(conversationId)
    const teamType = type === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM ?
      V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER : V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL
    try {
      const team = await ChatCore.sdk.teamService?.getTeamInfo(teamId, teamType)
      if (!this.current(generation, query) || team?.isValidTeam !== false) { return }
      // 沿旧resolveInvalidTeam：只有自己的成员记录明确inTeam=false才提示退出。
      let stillInTeam = true
      try {
        const members = await ChatCore.sdk.teamService?.getTeamMemberListByIds(teamId, teamType, [this.accountId])
        stillInTeam = members?.find(item => item.accountId === this.accountId)?.inTeam !== false
      } catch (_) {} // 与旧版一致，成员缺失或查询失败按未知处理，再尝试刷新云端群资料。
      if (!this.current(generation, query)) { return }
      if (!stillInTeam) { this.warning = true }
      else {
        const refreshed = await ChatCore.sdk.teamService?.getTeamInfoFromCloud(teamId, teamType)
        if (this.current(generation, query) && refreshed?.isValidTeam === false) { this.warning = true }
      }
    } catch (error) {
      // 成员记录可能已清理；只接受SDK明确的群不存在，绝不把网络异常当作退群。
      if (this.current(generation, query) && (error as V2NIMError)?.code === V2NIMErrorCode.V2NIM_ERROR_CODE_TEAM_NOT_EXIST) {
        this.warning = true
      }
    }
  }

  async confirm(): Promise<boolean> {
    const generation = this.generation, query = this.query
    if (!this.warning || this.busy || !this.current(generation, query)) { return false }
    this.busy = true
    try {
      if (this.local) {
        if (!ChatCore.sdk.localConversationService) { return false }
        await ChatCore.sdk.localConversationService.deleteConversation(this.conversationId, true)
      } else {
        if (!ChatCore.sdk.conversationService) { return false }
        await ChatCore.sdk.conversationService.deleteConversation(this.conversationId, true)
      }
      return this.current(generation, query)
    } catch (error) {
      if (this.local && this.current(generation, query) &&
        (error as V2NIMError)?.code === V2NIMErrorCode.V2NIM_ERROR_CODE_RESOURCE_NOT_EXIST && ChatCore.sdk.messageService) {
        try {
          // 退群事件可能已经删掉会话；仅补本地清历史，不删除漫游或同步其他端。
          await ChatCore.sdk.messageService.clearHistoryMessage({ conversationId: this.conversationId,
            clearMode: V2NIMClearHistoryMode.V2NIM_CLEAR_HISTORY_MODE_LOCAL })
          return this.current(generation, query)
        } catch (_) {}
      }
      return false
    }
    finally { if (generation === this.generation) { this.busy = false } }
  }

  hide(): void {
    if (this.active) {
      ChatCore.sdk.teamService?.off('onTeamLeft', this.removed)
      ChatCore.sdk.teamService?.off('onTeamDismissed', this.removed)
      ChatCore.sdk.teamService?.off('onTeamJoined', this.joined)
    }
    this.active = false; this.generation++; this.query++; this.warning = false; this.busy = false
  }
}
