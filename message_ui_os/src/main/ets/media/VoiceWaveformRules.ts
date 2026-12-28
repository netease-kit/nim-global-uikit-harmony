/** 2vp圆头柱，净间距4vp，最高24vp。录音与消息使用同一刻度。 */
export const VOICE_WAVEFORM_BAR_WIDTH: number = 2
export const VOICE_WAVEFORM_BAR_GAP: number = 4
export const VOICE_LOADING_HALF_CYCLE_MS: number = 600

/** 相邻柱相位相差60ms；负delay使整条波浪立即运行，不等每根柱依次启动。 */
export function voiceLoadingDelay(index: number): number {
  const column = Number.isFinite(index) ? Math.max(0, Math.floor(index)) : 0
  return -(column % 20) * 60
}

/** 仅用于结束加载时取一次过渡起点，不逐帧计算，也不作为真实振幅保存。 */
export function voiceLoadingHeight(index: number, elapsedMs: number): number {
  const elapsed = Number.isFinite(elapsedMs) ? elapsedMs : 0
  const phase = (elapsed - voiceLoadingDelay(index)) / (VOICE_LOADING_HALF_CYCLE_MS * 2)
  return 4 + 7 * (1 - Math.cos(phase * Math.PI * 2))
}

/** 共用绝对振幅刻度：低于-40dB只留1vp基线，保留轻声差异但抬升可见度。 */
export function voiceWaveformHeight(value: number): number {
  const amplitude = Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : 0
  const level = Math.max(0, Math.min(1, (20 * Math.log10(Math.max(0.01, amplitude)) + 40) / 40))
  return 1 + 23 * level
}
export function voiceWaveformBars(samples: number[], count: number): number[] {
  const size = Math.max(1, Math.min(128, Math.floor(count)))
  const bars: number[] = []
  for (let i = 0; i < size; i++) {
    const a = Math.floor(i * samples.length / size)
    const b = Math.min(samples.length, Math.max(a + 1, Math.floor((i + 1) * samples.length / size)))
    let energy = 0
    for (let k = a; k < b; k++) { const value = Number.isFinite(samples[k]) ? samples[k] : 0; energy += value * value }
    bars.push(b > a ? Math.sqrt(energy / (b - a)) : 0)
  }
  return bars
}

/** 不同气泡宽度仅改变柱数，余白不足一格；与抽样和播放进度独立。 */
export function voiceWaveformBarCount(width: number): number {
  return Math.max(1, Math.min(128, Math.floor(((Number.isFinite(width) ? Math.max(0, width) : 0) +
    VOICE_WAVEFORM_BAR_GAP) / (VOICE_WAVEFORM_BAR_WIDTH + VOICE_WAVEFORM_BAR_GAP))))
}

/** 仅为待解析状态提供稳定占位，同一消息重绘不随机跳动。 */
export function voicePlaceholderBars(messageId: string, count: number): number[] {
  let seed = 17
  for (let i = 0; i < messageId.length; i++) { seed = ((seed << 5) - seed + messageId.charCodeAt(i)) | 0 }
  const values: number[] = []
  for (let i = 0; i < count; i++) {
    seed = (Math.imul(seed, 1664525) + 1013904223) | 0
    const height = 4 + (seed >>> 0) % 11
    values.push(Math.pow(10, (((height - 1) / 23) * 40 - 40) / 20))
  }
  return values
}
