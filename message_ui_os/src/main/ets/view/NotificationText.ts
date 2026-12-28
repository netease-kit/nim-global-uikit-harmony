import { V2NIMMessage, V2NIMMessageNotificationAttachment, V2NIMMessageNotificationType as Notice,
  V2NIMUpdatedTeamInfo } from '@nimsdk/base'

export type NoticeFormat = (key: string, args: string[]) => string
interface NoticeExtension {
  lastOpt?: string
  yxAllowAt?: string
  yxAllowTop?: string
  yxMessageTop?: NoticeSticky
}
interface NoticeSticky { operation?: number }

function updatedGroup(info: V2NIMUpdatedTeamInfo | undefined, actor: string, format: NoticeFormat): string {
  if (!info) { return format('os_notice_group_updated', [actor]) }
  if (info.name !== undefined) { return format('os_notice_group_name', [actor, info.name]) }
  if (info.announcement !== undefined) { return format('os_notice_announcement', [actor]) }
  if (info.intro !== undefined) { return format('os_notice_intro', [actor]) }
  if (info.avatar !== undefined) { return format('os_notice_avatar', [actor]) }
  if (info.inviteMode !== undefined) {
    return format(info.inviteMode === 1 ? 'os_notice_invite_all' : 'os_notice_invite_admin', [actor])
  }
  if (info.updateInfoMode !== undefined) {
    return format(info.updateInfoMode === 1 ? 'os_notice_edit_all' : 'os_notice_edit_admin', [actor])
  }
  if (info.chatBannedMode !== undefined) {
    return format(info.chatBannedMode === 0 ? 'os_notice_unmute_all' : 'os_notice_mute_all', [])
  }
  if (info.agreeMode !== undefined) {
    return format(info.agreeMode === 0 ? 'os_notice_consent_on' : 'os_notice_consent_off', [actor])
  }
  if (info.joinMode !== undefined) {
    return format(info.joinMode === 0 ? 'os_notice_approval_off' : 'os_notice_approval_on', [actor])
  }
  if (info.serverExtension) {
    try {
      const extension = JSON.parse(info.serverExtension) as NoticeExtension | null
      if (extension?.lastOpt === 'yxAllowAt' && (extension.yxAllowAt === 'all' || extension.yxAllowAt === 'manager')) {
        return format(extension.yxAllowAt === 'all' ? 'os_notice_at_all' : 'os_notice_at_admin', [actor])
      }
      if (extension?.lastOpt === 'yxMessageTop' && (extension.yxMessageTop?.operation === 0 || extension.yxMessageTop?.operation === 1)) {
        return format(extension.yxMessageTop?.operation === 0 ? 'os_notice_pinned' : 'os_notice_unpinned', [actor])
      }
      if (extension?.lastOpt === 'yxAllowTop' && (extension.yxAllowTop === 'all' || extension.yxAllowTop === 'manager')) {
        return format(extension.yxAllowTop === 'all' ? 'os_notice_pin_all' : 'os_notice_pin_admin', [actor])
      }
    } catch (_) { /* 坏扩展保留通用事件文案，不让通知行消失。 */ }
  }
  return format('os_notice_group_updated', [actor])
}

/** 只投影SDK通知附件的展示语义，不改SDK实体或重写其协议。 */
export function notificationText(message: V2NIMMessage, name: (id: string) => string, format: NoticeFormat): string {
  if (message.messageType === 10) { return message.text?.trim() || format('os_notice_message', []) }
  const attachment = message.attachment as V2NIMMessageNotificationAttachment | undefined
  const actor = name(message.senderId || '') || format('os_notice_member', [])
  const targets = (attachment?.targetIds ?? [])
    .filter((id: string): boolean => typeof id === 'string' && id.trim().length > 0)
    .map((id: string): string => name(id))
    .filter((value: string): boolean => value.trim().length > 0).join(', ')
  if (!targets && attachment && [Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_KICK,
    Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_KICK, Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_OWNER_TRANSFER,
    Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_OWNER_TRANSFER, Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_ADD_MANAGER,
    Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_ADD_MANAGER, Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_REMOVE_MANAGER,
    Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_REMOVE_MANAGER, Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_BANNED_TEAM_MEMBER,
    Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_BANNED_TEAM_MEMBER].includes(attachment.type)) {
    return message.text?.trim() || format('os_notice_group_updated', [actor])
  }
  const target = targets || actor
  switch (attachment?.type) {
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_INVITE:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_INVITE:
      return targets ? format('os_notice_invited', [actor, targets]) : format('os_notice_group_updated', [actor])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_KICK:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_KICK:
      return format('os_notice_removed', [target])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_LEAVE:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_LEAVE:
      return format('os_notice_left', [actor])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_DISMISS:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_DISMISS:
      return format('os_notice_disbanded', [actor])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_OWNER_TRANSFER:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_OWNER_TRANSFER:
      return format('os_notice_transferred', [actor, target])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_APPLY_PASS:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_APPLY_PASS:
      return format('os_notice_joined', [target])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_INVITE_ACCEPT:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_INVITE_ACCEPT:
      return format('os_notice_joined', [actor])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_ADD_MANAGER:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_ADD_MANAGER:
      return format('os_notice_admin_added', [target])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_REMOVE_MANAGER:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_REMOVE_MANAGER:
      return format('os_notice_admin_removed', [target])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_BANNED_TEAM_MEMBER:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_BANNED_TEAM_MEMBER:
      return format(attachment?.chatBanned === undefined ? 'os_notice_member_updated' :
        attachment.chatBanned ? 'os_notice_member_muted' : 'os_notice_member_unmuted', [target])
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_TEAM_UPDATE_TINFO:
    case Notice.V2NIM_MESSAGE_NOTIFICATION_TYPE_SUPER_TEAM_UPDATE_TINFO:
      return updatedGroup(attachment?.updatedTeamInfo, actor, format)
    default:
      return message.text?.trim() || format('os_notice_message', [])
  }
}
