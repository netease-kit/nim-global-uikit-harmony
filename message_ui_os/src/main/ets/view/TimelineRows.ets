import { MessageModel } from '../model/MessageModel'

/** 一条SDK消息对应一条显示行，直接引用原Model，保留稳定定位索引。 */
@ObservedV2
export class TimelineRow {
  @Trace models: MessageModel[]
  @Trace previous?: MessageModel
  startIndex: number
  constructor(model: MessageModel, index: number) { this.models = [model]; this.startIndex = index }
  get key(): string { return this.models[0].message.messageClientId }
  contains(id: string): boolean { return this.models.some((model: MessageModel): boolean => model.message.messageClientId === id) }
}

export function timelineRows(messages: MessageModel[]): TimelineRow[] {
  return messages.map((model: MessageModel, index: number): TimelineRow => new TimelineRow(model, index))
}

/** 保留旧调用签名供辅助页使用；图片始终逐条展示，不再有堆叠状态。 */
export function displayTimelineRows(messages: MessageModel[], _expandedIds: string[], _selecting: boolean): TimelineRow[] {
  return timelineRows(messages)
}
