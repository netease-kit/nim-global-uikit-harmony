import { MessageModel } from '../model/MessageModel'

/** 只选择已有模型的显示集合；嵌入内容与会话相册保持独立，绝不改写SDK数据。 */
export function previewMedia(messages: MessageModel[], gallery: MessageModel[], selectedId: string,
  embeddedMessages?: MessageModel[]): MessageModel[] {
  const source = embeddedMessages === undefined ? (gallery.length > 0 ? gallery : messages) : embeddedMessages
  if (embeddedMessages !== undefined && !source.some((model: MessageModel): boolean => model.message.messageClientId === selectedId)) {
    return []
  }
  return source.filter((model: MessageModel): boolean => model.message.messageType === 1 || model.message.messageType === 3)
    .sort((a: MessageModel, b: MessageModel): number => a.message.createTime - b.message.createTime)
}
