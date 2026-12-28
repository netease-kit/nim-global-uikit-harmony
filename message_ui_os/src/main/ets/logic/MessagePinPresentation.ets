import { V2NIMMessagePin, V2NIMUser, V2NIMFriend, V2NIMTeamMember } from '@nimsdk/base'
import { formatChatTimestamp, osDisplayName, osDisplayAvatar, osAvatarName } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'

/** 标记列表沿用聊天消息时间格式与规则。 */
export function messagePinDate(timestamp: number, language: string, now: number = Date.now()): string {
  return formatChatTimestamp(timestamp, now, language)
}

/** 仅含派生展示字段，SDK 消息、用户及好友对象始终保留原引用。 */
export class MessagePinSender {
  accountId: string = ''
  name: string = ''
  avatar: string = ''
  avatarName: string = ''
}

export function messagePinSender(pin: V2NIMMessagePin, model: MessageModel | undefined,
  users: V2NIMUser[], friends: V2NIMFriend[], members: V2NIMTeamMember[] = []): MessagePinSender {
  const id = model?.message.senderId ?? pin.messageRefer.senderId
  const user = model?.sender ?? users.find((item: V2NIMUser): boolean => item.accountId === id)
  const friend = model?.senderFriend ?? friends.find((item: V2NIMFriend): boolean => item.accountId === id)
  const member = model?.senderMember ?? members.find((item: V2NIMTeamMember): boolean => item.accountId === id)
  const sender = new MessagePinSender()
  sender.accountId = id
  sender.name = osDisplayName(id, user, friend, member, model?.message.isSelf ?? false)
  sender.avatar = osDisplayAvatar(user, friend)
  sender.avatarName = osAvatarName(id, user, friend)
  return sender
}

/** 列表只显示摘要；媒体及链接的完整交互仍通过整卡定位回原聊天。 */
export function messagePinPreview(model?: MessageModel): ResourceStr {
  if (!model) { return $r('app.string.os_msg_pin_unavailable') }
  if (model.message.messageType === 0) { return model.message.text ?? '' }
  if (model.message.messageType === 1) { return $r('app.string.os_msg_photo') }
  if (model.message.messageType === 2) { return $r('app.string.os_msg_voice_history', model.duration.toString()) }
  if (model.message.messageType === 3) { return $r('app.string.os_msg_video') }
  if (model.message.messageType === 4) { return model.location?.address || $r('app.string.os_msg_location') }
  if (model.message.messageType === 6) { return model.file?.name || $r('app.string.os_msg_file') }
  if (model.message.messageType === 12) {
    return model.call?.type === 2 ? $r('app.string.os_msg_video_call') : $r('app.string.os_msg_voice_call')
  }
  if (model.merge) { return model.merge.sessionName || $r('app.string.os_msg_chat_history') }
  if (model.multiLine) { return model.copyText }
  return model.customSummary || model.message.text || $r('app.string.os_msg_unsupported')
}
