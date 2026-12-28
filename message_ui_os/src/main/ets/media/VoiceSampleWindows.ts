/** 对齐较疏的波形，4～24窗覆盖整段；每窗需约500ms取得系统首批振幅。 */
export function voiceSampleWindows(durationMs: number): number[] {
  const duration = Number.isFinite(durationMs) ? Math.max(1, durationMs) : 1
  const count = Math.max(4, Math.min(24, Math.ceil(duration / 1000)))
  const starts: number[] = []
  for (let i = 0; i < count; i++) {
    starts.push(Math.round(Math.max(0, Math.min(Math.max(0, duration - 700), duration * (i + 0.5) / count - 250))))
  }
  return starts
}
export function interpolateVoicePeaks(peaks: number[], count: number = 64): number[] {
  if (peaks.length === 0) { return [] }
  const result: number[] = []
  for (let i = 0; i < count; i++) {
    const position = (i + 0.5) * peaks.length / count - 0.5
    const first = Math.max(0, Math.min(peaks.length - 1, Math.floor(position)))
    const second = Math.max(0, Math.min(peaks.length - 1, Math.ceil(position)))
    const fraction = position <= 0 ? 0 : position - Math.floor(position)
    result.push(peaks[first] + (peaks[second] - peaks[first]) * fraction)
  }
  return result
}
