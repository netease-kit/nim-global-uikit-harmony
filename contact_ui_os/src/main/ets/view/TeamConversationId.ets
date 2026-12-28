import { V2NIMTeamType } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'

/** UI路由、共享内容与设置使用同一原生群会话标识；不查询或保存业务状态。 */
export function teamConversationId(teamId: string, teamType: V2NIMTeamType = V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL): string {
  return teamType === V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER ?
    ChatCore.sdk.conversationIdUtil.superTeamConversationId(teamId) : ChatCore.sdk.conversationIdUtil.teamConversationId(teamId)
}
