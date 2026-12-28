/** 固定宽度裁切层的位移；波形反向平移后仍与底层对齐，不随进度重新布局。 */
export function voiceWaveformRevealX(ratio: number, width: number, rtl: boolean): number {
  return width * (1 - ratio) * (rtl ? 1 : -1)
}

/** 仅决定真实进度样本之间的UI过渡，不外推或改写播放器位置。 */
export class VoiceProgressMotion {
  private id: string = ''
  private active: boolean = false
  private progress: number = 0
  private at: number = 0

  reset(): void { this.id = ''; this.active = false; this.progress = 0; this.at = 0 }

  /** -1表示重复样本无需重启；0表示立即对齐。 */
  durationFor(id: string, active: boolean, progress: number, now: number): number {
    const same = id === this.id && active === this.active
    if (same && progress === this.progress) { return -1 }
    const elapsed = now - this.at
    const duration = same && active && progress > this.progress && Number.isFinite(elapsed) && elapsed > 0 && elapsed < 1500 ?
      Math.min(1500, Math.max(100, Math.ceil(elapsed * 1.25 + 16))) : 0
    this.id = id; this.active = active; this.progress = progress; this.at = now
    return duration
  }
}

export class VoicePlaybackPlan {
  restart: boolean = false
  from: number = 0
  to: number = 0
  duration: number = 0
}

/** 只对播放器已确认的位置做短线性过渡；同次播放不因延迟样本或校时向后跳。 */
export class VoicePlaybackTimeline {
  private id: string = ''
  private playing: boolean = false
  private ratio: number = 0
  private at: number = 0
  reset(): void { this.id = ''; this.playing = false; this.ratio = 0; this.at = 0 }
  plan(id: string, playing: boolean, position: number, duration: number, now: number, _reflow: boolean = false): VoicePlaybackPlan {
    const result = new VoicePlaybackPlan()
    const total = Number.isFinite(duration) ? Math.max(0, duration) : 0
    const actual = Number.isFinite(position) ? Math.max(0, Math.min(position, total)) : 0
    const confirmed = total > 0 ? actual / total : 0
    const continuing = id === this.id && playing && this.playing
    const target = continuing ? Math.max(this.ratio, confirmed) : confirmed
    if (id === this.id && playing === this.playing && target === this.ratio) { return result }
    const elapsed = now - this.at
    result.restart = true
    result.from = continuing ? this.ratio : target
    result.to = target
    result.duration = continuing && target > this.ratio ?
      (Number.isFinite(elapsed) && elapsed > 0 ? Math.min(180, Math.max(40, elapsed)) : 100) : 0
    this.id = id; this.playing = playing; this.ratio = target; this.at = now
    return result
  }
}
