import { common } from '@kit.AbilityKit'
import { media } from '@kit.MediaKit'

/** 每次提示音独占播放器和资源，旧回调不能释放新一轮资源。 */
export class NotificationTone {
  private context: common.Context
  private player?: media.AVPlayer
  private rawOpen: boolean = false
  private stopped: boolean = false
  private stopTask?: Promise<void>
  constructor(context: common.Context) { this.context = context }
  async start(): Promise<void> {
    const player = await media.createAVPlayer()
    if (this.stopped) { await player.release(); return }
    this.player = player
    player.on('error', () => { this.stop() })
    player.on('stateChange', (state: string) => {
      if (this.stopped) { return }
      if (state === 'initialized') { player.prepare().catch(() => this.stop()) }
      if (state === 'prepared') { player.play().catch(() => this.stop()) }
      if (state === 'completed') { this.stop() }
    })
    const descriptor = await this.context.resourceManager.getRawFd('notification.wav')
    this.rawOpen = true
    if (this.stopped) { this.closeRaw(); return }
    player.fdSrc = descriptor
  }
  stop(): Promise<void> {
    if (this.stopTask) { return this.stopTask }
    this.stopped = true
    const player = this.player
    this.player = undefined
    this.stopTask = (player ? player.release().catch(() => {}) : Promise.resolve()).finally(() => this.closeRaw())
    return this.stopTask
  }
  private closeRaw(): void {
    if (!this.rawOpen) { return }
    this.rawOpen = false
    try { this.context.resourceManager.closeRawFd('notification.wav') } catch (error) {}
  }
}
