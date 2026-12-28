/** LazyForEach 的轻量原生实体数据源。只保存引用，更新时通知当前可见窗口。 */
export class ContactDataSource<T> implements IDataSource {
  private items: T[] = []
  revision: number = 0
  private listeners: DataChangeListener[] = []
  totalCount(): number { return this.items.length }
  getData(index: number): T { return this.items[index] }
  replace(items: T[], key?: (item: T) => string): void {
    if (key !== undefined && this.items.length === items.length) {
      let changed = false
      for (let index = 0; index < items.length; index++) {
        if (key(this.items[index]) !== key(items[index])) { changed = true; break }
      }
      if (!changed) { return }
    }
    this.items = items
    this.revision++
    this.listeners.forEach(listener => listener.onDataReloaded())
  }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) { this.listeners.push(listener) }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener)
    if (index >= 0) { this.listeners.splice(index, 1) }
  }
}
