/** 只管理本页可见期的异步反馈；不取消或改写SDK/平台任务。 */
export class MessagePageTasks {
  private active: boolean = false
  private generation: number = 0
  show(): void { this.active = true; this.generation++ }
  hide(): void { this.active = false; this.generation++ }
  async run(task: () => Promise<void>, onComplete: () => void, onFailure: () => void): Promise<void> {
    if (!this.active) { return }
    const ticket = ++this.generation
    let failed = false
    try { await task() } catch (_) { failed = true }
    if (!this.active || ticket !== this.generation) { return }
    if (failed) { onFailure() } else { onComplete() }
  }
}
