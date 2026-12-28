import { MessageModel } from '../model/MessageModel'
import { TimelineRow } from './TimelineRows'

/** 只保存原 Model 引用；数据变化时线性维护索引，滚动构建时不再扫描整个会话。 */
export class TimelineDataSource implements IDataSource {
  private items: TimelineRow[] = []
  private byId: Map<string, TimelineRow> = new Map<string, TimelineRow>()
  private listeners: DataChangeListener[] = []

  totalCount(): number { return this.items.length }
  getData(index: number): TimelineRow { return this.items[index] }
  indexOf(id: string): number { return this.byId.get(id)?.startIndex ?? -1 }
  previous(model: MessageModel): MessageModel | undefined {
    return this.byId.get(model.message.messageClientId)?.previous
  }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) { this.listeners.push(listener) }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener)
    if (index >= 0) { this.listeners.splice(index, 1) }
  }

  update(messages: MessageModel[]): void {
    const next: TimelineRow[] = []
    const nextById: Map<string, TimelineRow> = new Map<string, TimelineRow>()
    let previous: MessageModel | undefined = undefined
    messages.forEach((model: MessageModel, index: number): void => {
      const id = model.message.messageClientId
      const row = this.byId.get(id) ?? new TimelineRow(model, index)
      // Trace 只更新真正变化的引用；相同 ID 替换 Model 和前驱改变均能刷新已挂载行。
      if (row.models[0] !== model) { row.models = [model] }
      if (row.previous !== previous) { row.previous = previous }
      row.startIndex = index
      next.push(row)
      nextById.set(id, row)
      previous = model
    })

    let prefix = 0
    while (prefix < this.items.length && prefix < next.length && this.items[prefix] === next[prefix]) { prefix++ }
    let suffix = 0
    while (suffix < this.items.length - prefix && suffix < next.length - prefix &&
      this.items[this.items.length - suffix - 1] === next[next.length - suffix - 1]) { suffix++ }
    const removed = this.items.length - prefix - suffix
    const added = next.length - prefix - suffix
    this.items = next
    this.byId = nextById

    const operations: DataOperation[] = []
    if (removed > 0 && added > 0) {
      // 重排或分散结构变更交给原生稳定 key 比较，避免同一批次同索引删/增的歧义。
      operations.push({ type: DataOperationType.RELOAD })
    } else if (removed > 0) {
      operations.push({ type: DataOperationType.DELETE, index: prefix, count: removed })
    } else if (added > 0) {
      operations.push({ type: DataOperationType.ADD, index: prefix, count: added })
    }
    if (operations.length > 0) {
      this.listeners.forEach((listener: DataChangeListener): void => listener.onDatasetChange(operations))
    }
  }
}
