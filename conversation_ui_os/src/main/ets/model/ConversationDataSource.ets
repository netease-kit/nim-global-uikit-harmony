import { ConversationModel } from './ConversationModel'

/** List惰性实例化使用，实体仍由业务State持有。 */
export class ConversationDataSource implements IDataSource {
  private items: ConversationModel[] = []
  private listeners: DataChangeListener[] = []
  totalCount(): number { return this.items.length }
  getData(index: number): ConversationModel { return this.items[index] }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) { this.listeners.push(listener) }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((item: DataChangeListener) => item !== listener)
  }

  /** 仅一项在列表内平移（置顶／取消置顶）时返回单次 MOVE；无法表达时才回退整表重载。 */
  private singleMove(previous: string[], next: string[]): DataMoveOperation | undefined {
    if (previous.length !== next.length) { return undefined }
    let first = 0
    while (first < previous.length && previous[first] === next[first]) { first++ }
    if (first === previous.length) { return undefined }
    const unchanged = (ids: string[]): boolean =>
      ids.every((id: string, index: number): boolean => id === next[index])
    // 置顶：新排在 first 的项原先在更靠后的 up 位，向上移动。
    const up = previous.indexOf(next[first], first + 1)
    if (up > first) {
      const moved: string[] = previous.slice()
      moved.splice(up, 1)
      moved.splice(first, 0, next[first])
      if (unchanged(moved)) { return { type: DataOperationType.MOVE, index: { from: up, to: first } } }
    }
    // 取消置顶：当前排在 first 的项移到后面原位。
    const down = next.indexOf(previous[first], first + 1)
    if (down > first) {
      const moved: string[] = previous.slice()
      moved.splice(first, 1)
      moved.splice(down, 0, previous[first])
      if (unchanged(moved)) { return { type: DataOperationType.MOVE, index: { from: first, to: down } } }
    }
    return undefined
  }

  update(items: ConversationModel[]): void {
    const previous = this.items.map((model: ConversationModel): string => model.conversation.conversationId)
    const next = items.map((model: ConversationModel): string => model.conversation.conversationId)
    const same = previous.length === next.length &&
      previous.every((id: string, index: number): boolean => id === next[index])
    const operation = same ? undefined : this.singleMove(previous, next)
    this.items = items
    // 顺序不变时行内容由 ConversationModel 的 @Trace 驱动，无需重建子组件。
    if (same) { return }
    if (operation !== undefined) {
      this.listeners.forEach((listener: DataChangeListener) => listener.onDatasetChange([operation]))
      return
    }
    this.listeners.forEach((listener: DataChangeListener) => listener.onDatasetChange([{ type: DataOperationType.RELOAD }]))
  }
}
