import { V2NIMTeam, V2NIMTeamType } from '@nimsdk/base'

interface DiscussionExtension { im_ui_kit_group?: boolean }

/** 两种群都走SDK NORMAL；讨论组只由旧UIKit的服务端扩展标记区分。 */
export function osIsDiscussionTeam(team?: V2NIMTeam): boolean {
  if (team?.teamType !== V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL || !team.serverExtension) { return false }
  // 兼容早期裸关键字；JSON必须是真布尔值，false或其他字段文本不能误判。
  if (team.serverExtension === 'im_ui_kit_group') { return true }
  try {
    const extension = JSON.parse(team.serverExtension) as DiscussionExtension | null
    return extension !== null && extension.im_ui_kit_group === true
  } catch (_) { return false }
}

export function osJoinedTeams(teams: V2NIMTeam[], discussion: boolean | undefined, query: string): V2NIMTeam[] {
  const term = query.trim().toLocaleLowerCase()
  return teams.filter(team => team.isValidTeam && team.teamType === V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL &&
    (discussion === undefined || osIsDiscussionTeam(team) === discussion) && (!term || team.name.toLocaleLowerCase().includes(term) || team.teamId.toLocaleLowerCase().includes(term)))
}
