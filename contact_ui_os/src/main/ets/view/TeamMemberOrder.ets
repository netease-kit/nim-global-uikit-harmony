import { V2NIMTeamMember, V2NIMTeamMemberRole } from '@nimsdk/base'

/** 沿国内群成员顺序：群主、管理员、普通成员；同角色按入群时间，等值保持SDK顺序。 */
export function compareTeamMembers(left: V2NIMTeamMember, right: V2NIMTeamMember): number {
  const rank = (member: V2NIMTeamMember): number => member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER ? 0 :
    member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER ? 1 : 2
  return rank(left) - rank(right) || (left.joinTime ?? 0) - (right.joinTime ?? 0)
}
