/** 页级滚动意图，不持有 SDK、消息副本或计时器。 */
export class TimelinePosition {
  followingLatest: boolean = true
  pendingLatest: boolean = false
  anchorId: string = ''
  private lastMessageId: string = ''
  private lastCount: number = 0
  get hasPending(): boolean { return this.pendingLatest || this.anchorId.length > 0 }
  reset(anchorId: string = ''): void {
    this.lastMessageId = ''; this.lastCount = 0
    if (anchorId) { this.requestAnchor(anchorId) } else { this.requestLatest() }
  }
  requestLatest(): void { this.followingLatest = true; this.pendingLatest = true; this.anchorId = '' }
  requestAnchor(id: string): void { this.followingLatest = false; this.pendingLatest = false; this.anchorId = id }
  complete(): void { this.pendingLatest = false; this.anchorId = '' }
  messagesChanged(lastId: string, ownMessage: boolean, count: number): void {
    const appended = this.lastMessageId.length > 0 && lastId !== this.lastMessageId && count > this.lastCount
    this.lastMessageId = lastId; this.lastCount = count
    if (!lastId || this.anchorId) { return }
    if (this.followingLatest || appended && ownMessage) { this.requestLatest() }
  }
  viewportChanged(): void { if (this.followingLatest) { this.requestLatest() } }
  observeUserPosition(atBottom: boolean): void {
    this.followingLatest = atBottom
    if (!atBottom) { this.complete() }
  }
}
