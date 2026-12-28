/**
 * 跨页面统一的身份展示规则。输入只接受 SDK 返回的数据引用或字段，不复制 SDK 实体。
 * 好友备注优先，其次群昵称，再到好友／用户名称，最后回退账号 ID。
 */
import { V2NIMUser, V2NIMFriend, V2NIMTeamMember } from '@nimsdk/base'

export function osDisplayName(accountId: string, user?: V2NIMUser, friend?: V2NIMFriend,
  member?: V2NIMTeamMember, currentUser: boolean = false): string {
  const alias = friend?.alias?.trim() ?? ''
  const teamNick = member?.teamNick?.trim() ?? ''
  const userName = (user ?? friend?.userProfile)?.name?.trim() ?? ''
  if (currentUser) { return teamNick || userName || accountId }
  return alias || teamNick || userName || accountId
}

export function osDisplayAvatar(user?: V2NIMUser, friend?: V2NIMFriend): string {
  return user?.avatar ?? friend?.userProfile?.avatar ?? ''
}

/** 与旧 nimkit getAvatarName 一致：头像占位只使用用户资料名，不使用备注或群昵称。 */
export function osAvatarName(accountId: string, user?: V2NIMUser, friend?: V2NIMFriend): string {
  return (user ?? friend?.userProfile)?.name?.trim() || accountId
}
