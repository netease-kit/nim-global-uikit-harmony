/** 包含间距的子项宽度决定自然宽度，换行时取最宽行；不依赖收发方向。 */
export function reactionLayoutWidth(itemWidths: number[], maxWidth: number): number {
  const limit = Math.max(1, Number.isFinite(maxWidth) ? maxWidth : 1)
  let line = 0, widest = 0
  itemWidths.forEach((width: number) => {
    const item = Math.min(limit, Math.max(0, Number.isFinite(width) ? width : 0))
    if (line > 0 && line + item > limit) { widest = Math.max(widest, line); line = 0 }
    line += item
  })
  return Math.max(1, Math.min(limit, Math.max(widest, line)))
}

/** 外侧评论占用的真实高度；焦点消息压缩时只压正文，保留完整评论。 */
export function reactionLayoutHeight(itemWidths: number[], maxWidth: number): number {
  const limit = Math.max(1, Number.isFinite(maxWidth) ? maxWidth : 1)
  let rows = 1, line = 0
  itemWidths.forEach((width: number) => {
    const item = Math.min(limit, Math.max(0, Number.isFinite(width) ? width : 0))
    if (line > 0 && line + item > limit) { rows++; line = 0 }
    line += item
  })
  return itemWidths.length > 0 ? rows * 32 : 0
}

/** 单个不标数为圆；标数徽章按个位/两位/99+分三档，档内固定宽度，避免数字跳动。 */
export function reactionBadgeWidth(count: number, maxWidth: number): number {
  const width = count > 99 ? 60 : count > 9 ? 52 : count > 1 ? 44 : 28
  return Math.min(width, Math.max(1, maxWidth))
}
export function reactionCountLabel(count: number): string {
  return count > 99 ? '99+' : Math.max(1, Math.floor(Number.isFinite(count) ? count : 1)).toString()
}

/** SDK通知不保证同一index位置稳定；已展示的维持先后，新表情只追加到队尾。 */
export function stableReactionIndices(previous: number[], incoming: number[]): number[] {
  const current = new Set<number>(incoming)
  const old = new Set<number>(previous)
  return previous.filter((index: number): boolean => current.has(index))
    .concat(Array.from(current).filter((index: number): boolean => !old.has(index)))
}

/** 气泡足够长时按气泡宽度；不足时撑到窗格 70% 再换行；媒体不超过自身宽度。 */
export function reactionWidthLimit(viewportWidth: number, maxWidth: number, mediaWidth?: number, contentWidth: number = 0): number {
  const maximum = Number.isFinite(maxWidth) ? Math.max(1, maxWidth) : 1
  const media = mediaWidth !== undefined && Number.isFinite(mediaWidth) ? Math.max(32, mediaWidth) : maximum
  if (mediaWidth !== undefined && Number.isFinite(mediaWidth)) { return Math.max(1, Math.min(maximum, media)) }
  const expansion = Number.isFinite(viewportWidth) ? Math.max(1, viewportWidth * 0.7) : maximum
  const content = Number.isFinite(contentWidth) && contentWidth > 0 ? contentWidth : 0
  return Math.max(1, Math.min(maximum, Math.max(content, expansion)))
}

/** 每行保留原顺序，统一从 start 侧排列；新表情追加到 end，换行后下一行仍从 start 开始。 */
export function reactionLineIndices(itemWidths: number[], maxWidth: number): number[][] {
  const limit = Math.max(1, maxWidth)
  const rows: number[][] = []
  let row: number[] = [], used = 0
  itemWidths.forEach((width: number, index: number): void => {
    const size = Math.min(limit, Math.max(0, Number.isFinite(width) ? width : 0))
    if (row.length > 0 && used + size > limit) { rows.push(row); row = []; used = 0 }
    row.push(index); used += size
  })
  if (row.length > 0) { rows.push(row) }
  return rows
}
