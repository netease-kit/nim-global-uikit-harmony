import { V2NIMMessage } from '@nimsdk/base'

/** 单个转发目标的本次进度；只保留SDK新实体原引用，失败重试不重发已成功部分。 */
export class ForwardAttempt {
  completedIds: Set<string> = new Set<string>()
  prepared: Map<string, V2NIMMessage> = new Map<string, V2NIMMessage>()
  merged: boolean = false
  mergedMessage?: V2NIMMessage
  noteSent: boolean = false
  noteMessage?: V2NIMMessage
  private scope: string = ''
  private note: string = ''
  private permitted: () => boolean
  constructor(permitted: () => boolean = () => true) { this.permitted = permitted }
  current(): boolean { return this.permitted() }

  bind(scope: string, note: string): void {
    if (this.scope !== scope) {
      this.scope = scope
      this.completedIds.clear(); this.prepared.clear()
      this.merged = false; this.mergedMessage = undefined
      this.noteSent = false; this.noteMessage = undefined
      this.note = ''
    }
    if (this.note !== note) { this.note = note; this.noteSent = false; this.noteMessage = undefined }
  }
}
