import { V2NIMCreateTeamParams, V2NIMTeamType, V2NIMTeamJoinMode, V2NIMTeamInviteMode, V2NIMTeamAgreeMode,
  V2NIMTeamUpdateInfoMode, V2NIMTeamUpdateExtensionMode } from '@nimsdk/base'

/** 只加工SDK原生创建参数；既有State负责提交、时序保护和真实回读。 */
export function teamCreationParams(name: string, intro: string, avatar: string, discussion: boolean, names: string[]): V2NIMCreateTeamParams {
  const params: V2NIMCreateTeamParams = { name: name.trim() || names.filter(value => value.length > 0).join('、').slice(0, 30), intro, avatar, teamType: V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL }
  if (discussion) {
    params.serverExtension = JSON.stringify({ im_ui_kit_group: true })
    params.joinMode = V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE
    params.inviteMode = V2NIMTeamInviteMode.V2NIM_TEAM_INVITE_MODE_ALL
    params.agreeMode = V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_NO_AUTH
    params.updateInfoMode = V2NIMTeamUpdateInfoMode.V2NIM_TEAM_UPDATE_INFO_MODE_ALL
    params.updateExtensionMode = V2NIMTeamUpdateExtensionMode.V2NIM_TEAM_UPDATE_EXTENSION_MODE_ALL
  }
  return params
}
