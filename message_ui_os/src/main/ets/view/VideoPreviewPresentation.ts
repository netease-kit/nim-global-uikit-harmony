/** 展示几何和时间，不持有媒体或SDK对象。 */
export class VideoPreviewSize {
  constructor(public width: number, public height: number) {}
}
export function videoPreviewSize(width: number, height: number, availableWidth: number, availableHeight: number): VideoPreviewSize {
  const valid = width > 0 && height > 0 && Number.isFinite(width) && Number.isFinite(height)
  const ratio = valid ? width / height : 16 / 9
  const boxWidth = Math.max(1, availableWidth), boxHeight = Math.max(1, availableHeight)
  const w = Math.min(boxWidth, boxHeight * ratio)
  return new VideoPreviewSize(w, w / ratio)
}
export function videoPreviewClock(seconds: number): string {
  const value = Math.max(0, Math.ceil(Number.isFinite(seconds) ? seconds : 0))
  return `${Math.floor(value / 60)}:${(value % 60).toString().padStart(2, '0')}`
}
