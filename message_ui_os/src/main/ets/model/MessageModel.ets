import {
  V2NIMMessage, V2NIMMessageAIStatus, V2NIMMessageAIStreamStatus, V2NIMUser, V2NIMMessageQuickComment, V2NIMTeamMessageReadReceipt,
  V2NIMMessageFileAttachment, V2NIMMessageAudioAttachment, V2NIMMessageLocationAttachment,
  V2NIMMessageCallAttachment, V2NIMFriend, V2NIMTeamMember
} from '@nimsdk/base'

import { canSelect } from '../logic/MessagePolicy'
import { MergePayload, MultiLineData, parseMerge, parseMultiLine } from '../custom/CustomPayload'
import { CustomMessageExtension } from '../custom/CustomMessageExtension'
import { osDisplayName, osDisplayAvatar, osAvatarName } from '@nimkit-overseas/chat_core_os'
export { MergeAbstract, MergePayload, MultiLineData } from '../custom/CustomPayload'

interface ForwardLocalFlags { isServerAntispam?: boolean }

export class ReactionCount {
  index: number
  count: number = 0
  hasSelf: boolean = false
  constructor(index: number) { this.index = index }
}

@ObservedV2
export class MessageModel {
  @Trace message: V2NIMMessage
  @Trace sender?: V2NIMUser
  @Trace senderFriend?: V2NIMFriend
  @Trace senderMember?: V2NIMTeamMember
  @Trace reactions: V2NIMMessageQuickComment[] = []
  @Trace receipt?: V2NIMTeamMessageReadReceipt
  @Trace p2pRead: boolean = false
  @Trace recalled: boolean = false
  @Trace originalText: string = ''
  @Trace reply?: MessageModel
  @Trace replyMissing: boolean = false
  @Trace playing: boolean = false
  @Trace audioPositionMs: number = 0
  @Trace audioDurationMs: number = 0
  @Trace audioWaveform: number[] = []
  @Trace transferProgress: number = 0
  @Trace localMediaUri: string = ''
  @Trace videoCoverUri: string = ''
  @Trace mergeMessages: MessageModel[] = []
  @Trace mergeLoading: boolean = false
  @Trace mergeFailed: boolean = false
  constructor(message: V2NIMMessage) { this.message = message }
  get copyText(): string {
    const value = this.multiLine
    return value ? (value.title && value.body ? `${value.title}\n${value.body}` : value.title || value.body) : this.message.text ?? ''
  }
  get selectable(): boolean {
    const config = this.message.aiConfig
    const status = config?.aiStreamStatus ?? V2NIMMessageAIStreamStatus.V2NIM_MESSAGE_AI_STREAM_STATUS_GENERATED
    const unfinished = config?.aiStatus === V2NIMMessageAIStatus.V2NIM_MESSAGE_AI_STATUS_RESPONSE &&
      ![V2NIMMessageAIStreamStatus.V2NIM_MESSAGE_AI_STREAM_STATUS_NONE,
        V2NIMMessageAIStreamStatus.V2NIM_MESSAGE_AI_STREAM_STATUS_STOPPED,
        V2NIMMessageAIStreamStatus.V2NIM_MESSAGE_AI_STREAM_STATUS_UPDATED,
        V2NIMMessageAIStreamStatus.V2NIM_MESSAGE_AI_STREAM_STATUS_GENERATED,
        V2NIMMessageAIStreamStatus.V2NIM_MESSAGE_AI_STREAM_STATUS_ABORTED].includes(status)
    return canSelect(this.recalled, this.message.sendingState, unfinished)
  }
  get forwardBlocked(): boolean {
    if (!this.selectable || this.reactionBlocked) { return true }
    try {
      const extension = JSON.parse(this.message.localExtension || '{}') as ForwardLocalFlags
      return Boolean(extension.isServerAntispam)
    } catch (_) { return false }
  }
  get reactionBlocked(): boolean {
    const errorCode = this.message.messageStatus?.errorCode
    return this.message.sendingState !== 1 || (errorCode !== undefined && errorCode !== 200)
  }
  get senderName(): string {
    return osDisplayName(this.message.senderId, this.sender, this.senderFriend, this.senderMember, this.message.isSelf)
  }
  get senderAvatar(): string { return osDisplayAvatar(this.sender, this.senderFriend) }
  get senderAvatarName(): string { return osAvatarName(this.message.senderId, this.sender, this.senderFriend) }
  get file(): V2NIMMessageFileAttachment | undefined {
    return this.message.attachment as V2NIMMessageFileAttachment | undefined
  }
  get mediaUri(): string { return this.localMediaUri || this.file?.path || this.file?.url || '' }
  get duration(): number {
    return Math.ceil(((this.message.attachment as V2NIMMessageAudioAttachment)?.duration ?? 0) / 1000)
  }
  get location(): V2NIMMessageLocationAttachment | undefined {
    return this.message.attachment as V2NIMMessageLocationAttachment | undefined
  }
  get call(): V2NIMMessageCallAttachment | undefined {
    return this.message.attachment as V2NIMMessageCallAttachment | undefined
  }
  get merge(): MergePayload | undefined {
    return this.message.messageType === 100 ? parseMerge(this.message.attachment?.raw) : undefined
  }
  get multiLine(): MultiLineData | undefined {
    return this.message.messageType === 100 ? parseMultiLine(this.message.attachment?.raw) : undefined
  }
  get customType(): number {
    if (this.message.messageType !== 100) { return 0 }
    try { const value = JSON.parse(this.message.attachment?.raw || '{}') as Record<string, number>; return value['type'] ?? 0 }
    catch (error) { return 0 }
  }
  get customContent(): string | undefined {
    if (this.message.messageType !== 100 || this.customType === 101 || this.customType === 102) { return undefined }
    try { return CustomMessageExtension.formatter?.parseReceived(this.message) } catch (error) { return undefined }
  }
  get customSummary(): string {
    if (this.message.messageType !== 100 || this.customType === 101 || this.customType === 102) { return '' }
    try { return CustomMessageExtension.formatter?.summary(this.message) ?? '' } catch (error) { return '' }
  }
  reactionCounts(accountId: string): ReactionCount[] {
    const result: ReactionCount[] = []
    const seen: Set<string> = new Set<string>()
    this.reactions.forEach((reaction: V2NIMMessageQuickComment): void => {
      const key = `${reaction.index}:${reaction.operatorId}`
      if (seen.has(key)) { return }
      seen.add(key)
      let summary = result.find((item: ReactionCount): boolean => item.index === reaction.index)
      if (!summary) { summary = new ReactionCount(reaction.index); result.push(summary) }
      summary.count++
      if (reaction.operatorId === accountId) { summary.hasSelf = true }
    })
    return result
  }
}
