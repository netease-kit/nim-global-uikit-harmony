import { V2NIMLastMessage, V2NIMLastMessageState, V2NIMMessageType, V2NIMMessageCallAttachment } from '@nimsdk/base'

interface MultiLinePreviewData { title?: string; body?: string }
interface CustomPreviewEnvelope { type?: number; data?: MultiLinePreviewData }

/** 仅解析UIKit自有101/102的展示摘要；消息和附件仍保留SDK原对象。 */
function customSummary(raw?: string): ResourceStr | undefined {
  if (!raw) { return undefined }
  try {
    const value = JSON.parse(raw) as CustomPreviewEnvelope | null
    if (value?.type === 101) { return $r('app.string.os_msg_chat_history') }
    if (value?.type === 102 && value.data) {
      const title = typeof value.data.title === 'string' ? value.data.title : ''
      const body = typeof value.data.body === 'string' ? value.data.body : ''
      return title || body
    }
  } catch (_) {}
  return undefined
}

/** 与国内会话摘要的类型选择一致；只本地化展示，不改写SDK载荷。 */
export function conversationSummary(message?: V2NIMLastMessage): ResourceStr {
  if (!message) { return '' }
  if (message.lastMessageState === V2NIMLastMessageState.V2NIM_MESSAGE_STATUS_REVOKE) {
    return message.text || $r('app.string.os_msg_recalled')
  }
  switch (message.messageType) {
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_TEXT: return (message.text ?? '').split('\n')[0]
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_IMAGE: return $r('app.string.os_photo')
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_AUDIO: return $r('app.string.os_voice')
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_VIDEO: return $r('app.string.os_video')
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_LOCATION: return $r('app.string.os_location')
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_FILE: return $r('app.string.os_file')
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_NOTIFICATION: return $r('app.string.os_conversation_notification')
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_TIPS: return $r('app.string.os_conversation_tip')
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_CALL:
      if (message.attachment) {
        const call = message.attachment as V2NIMMessageCallAttachment
        return call.type === 1 ? $r('app.string.os_msg_voice_call') : $r('app.string.os_msg_video_call')
      }
      break
    case V2NIMMessageType.V2NIM_MESSAGE_TYPE_CUSTOM:
      const preview = customSummary(message.attachment?.raw)
      if (preview !== undefined) { return preview }
      break
  }
  return message.text || $r('app.string.os_msg_unsupported')
}
