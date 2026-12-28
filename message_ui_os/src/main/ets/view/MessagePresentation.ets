import { OsEmojiCatalog } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'

/** 仅影响排版：原目录表情token保持原样，不转换发送内容。 */
export function standaloneEmoji(model: MessageModel): boolean {
  if (model.message.messageType !== 0 || model.reply || model.replyMissing) { return false }
  const value = (model.message.text ?? '').trim()
  if (OsEmojiCatalog.fromToken(value)) { return true }
  const points = Array.from(value)
  return points.length > 0 && points.length <= 3 && points.every((point: string): boolean => {
    const code = point.codePointAt(0) ?? 0
    return (code >= 0x1F000 && code <= 0x1FAFF) || code === 0xFE0F || code === 0x200D || (code >= 0x2600 && code <= 0x27BF)
  })
}

/** 未解析的会话ID不是可展示名称；无需为辅助页额外发起资料请求。 */
export function messageSceneTitle(title: string, conversationId: string): string {
  return title === conversationId ? '' : title
}

/** 宽度包含气泡自身padding；外侧为12边距、16回执/20留白，群入站另留36头像列（32头像+4间距）。 */
export function messageBubbleMaxWidth(availableWidth: number, group: boolean, selecting: boolean): number {
  return Math.max(48, availableWidth - (group ? 80 : 44) - (selecting ? 26 : 0))
}

/** 仅控制展示宽度，不改媒体时长；1秒短条278，60秒长条354（含两侧12padding）。 */
export function voiceContentWidth(duration: number, maxWidth: number): number {
  const seconds = Number.isFinite(duration) ? Math.max(1, Math.min(60, duration)) : 1
  const maximum = Number.isFinite(maxWidth) ? Math.max(0, Math.min(330, maxWidth)) : 0
  return maximum * (0.3 + 0.7 * (seconds - 1) / 59)
}

/** 已发图片/语音/视频的正文靠气泡末端对齐；引用块仍在上方独立左对齐。 */
export function messageBodyAlignsEnd(isSelf: boolean, messageType: number): boolean {
  return isSelf && (messageType === 1 || messageType === 2 || messageType === 3)
}

export class MessageMediaSize {
  width: number
  height: number
  constructor(width: number, height: number) { this.width = width; this.height = height }
}

/** 常规缩略图200×150，原图尺寸可用时保留比例，长截图限高280。 */
export function messageMediaSize(width: number, height: number, maxWidth: number): MessageMediaSize {
  const valid = Number.isFinite(width) && Number.isFinite(height) && width > 0 && height > 0
  const sourceWidth = valid ? width : 200
  const sourceHeight = valid ? height : 150
  const scale = Math.min(200 / sourceWidth, Math.max(1, maxWidth) / sourceWidth, 280 / sourceHeight)
  return new MessageMediaSize(sourceWidth * scale, sourceHeight * scale)
}

export function receiptReadRatio(read: number, unread: number): number {
  if (!Number.isFinite(read) || !Number.isFinite(unread) || read < 0 || unread < 0 || read + unread <= 0) { return 0 }
  return read / (read + unread)
}

/** 只有真实已读才显示勾；未知或空群回执仍用已发送圆圈，不伪造已读人数。 */
export function receiptIsRead(group: boolean, peerRead: boolean, read: number = 0, unread: number = 0): boolean {
  return group ? Number.isFinite(read) && Number.isFinite(unread) && read > 0 && unread === 0 : peerRead
}

/** 16vp坐标系中的8vp扇形，顺时针从12点开始。 */
export function receiptSectorPath(ratio: number, scale: number = 1): string {
  const value = Math.max(0, Math.min(1, ratio))
  if (!Number.isFinite(value) || value === 0) { return '' }
  if (value === 1) { return `M ${8 * scale} ${4 * scale} A ${4 * scale} ${4 * scale} 0 1 1 ${8 * scale} ${12 * scale} A ${4 * scale} ${4 * scale} 0 1 1 ${8 * scale} ${4 * scale} Z` }
  const angle = value * Math.PI * 2 - Math.PI / 2
  const x = 8 + Math.cos(angle) * 4
  const y = 8 + Math.sin(angle) * 4
  return `M ${8 * scale} ${8 * scale} L ${8 * scale} ${4 * scale} A ${4 * scale} ${4 * scale} 0 ${value > 0.5 ? 1 : 0} 1 ${x * scale} ${y * scale} Z`
}

/** 展示请求的代次与候选URI均不回写MessageModel。 */
export class MessageMediaRequest {
  private generation: number = 0
  private candidates: string[] = []
  private candidateIndex: number = 0
  private currentUri: string = ''
  private remoteStarted: boolean = false
  private fallbacks: string[] = []
  private fallbackIndex: number = 0
  private remote: () => Promise<string> = async (): Promise<string> => ''
  private publish: (uri: string) => void = (): void => {}
  private loading: (pending: boolean) => void = (): void => {}

  begin(localCandidates: string[], remote: () => Promise<string>, publish: (uri: string) => void,
    loading: (pending: boolean) => void = (): void => {}, fallbackCandidates: string[] = []): Promise<void> {
    this.generation++
    this.candidates = localCandidates.filter((uri: string, index: number): boolean => uri.length > 0 && localCandidates.indexOf(uri) === index)
    this.candidateIndex = 0
    this.remoteStarted = false
    this.fallbacks = fallbackCandidates.filter((uri: string, index: number): boolean => uri.length > 0 && fallbackCandidates.indexOf(uri) === index)
    this.fallbackIndex = 0
    this.remote = remote
    this.publish = publish
    this.loading = loading
    this.loading(false)
    this.show(this.candidates[0] ?? '')
    if (this.candidates.length === 0) { return this.loadRemote(this.generation) }
    return Promise.resolve()
  }

  cancel(): void {
    this.generation++
    this.currentUri = ''
    this.publish = (): void => {}
    this.loading = (): void => {}
  }

  async failed(uri: string): Promise<void> {
    if (!uri || uri !== this.currentUri) { return }
    if (this.remoteStarted) { this.showFallback(); return }
    this.candidateIndex++
    if (this.candidateIndex < this.candidates.length) { this.show(this.candidates[this.candidateIndex]); return }
    this.show('')
    await this.loadRemote(this.generation)
  }

  private show(uri: string): void { this.currentUri = uri; this.publish(uri) }

  private showFallback(): void {
    while (this.fallbackIndex < this.fallbacks.length) {
      const uri = this.fallbacks[this.fallbackIndex++]
      if (uri !== this.currentUri) { this.show(uri); return }
    }
    this.show('')
  }

  private async loadRemote(generation: number): Promise<void> {
    this.remoteStarted = true
    this.loading(true)
    const loader = this.remote
    try {
      const uri = await loader()
      if (generation === this.generation) {
        if (uri) { this.show(uri) } else { this.showFallback() }
      }
    } catch (error) {
      if (generation === this.generation) { this.showFallback() }
    } finally {
      if (generation === this.generation) { this.loading(false) }
    }
  }
}



/** 12vp圆环底图，避免Circle在新SDK中的同名API覆盖旧版声明。 */
export function receiptRingPath(scale: number = 1): string {
  return `M ${8 * scale} ${2.5 * scale} A ${5.5 * scale} ${5.5 * scale} 0 1 1 ${8 * scale} ${13.5 * scale} A ${5.5 * scale} ${5.5 * scale} 0 1 1 ${8 * scale} ${2.5 * scale} Z`
}

/** UI以秒展示1~60范围；保留原附件毫秒与播放源，不伪造或裁剪媒体。 */
export function voiceDurationText(duration: number): string {
  const seconds = Number.isFinite(duration) ? Math.max(1, Math.min(60, Math.floor(duration))) : 1
  return `${Math.floor(seconds / 60)}:${(seconds % 60).toString().padStart(2, '0')}`
}

export function voicePlaybackRatio(positionMs: number, durationMs: number): number {
  return Number.isFinite(positionMs) && Number.isFinite(durationMs) && durationMs > 0 ?
    Math.max(0, Math.min(1, positionMs / durationMs)) : 0
}

/** position.x为物理坐标，RTL显式从右向左，1vp游标始终留在波形内部。 */
export function voicePlayheadX(ratio: number, width: number, rtl: boolean): number {
  const progress = Number.isFinite(ratio) ? Math.max(0, Math.min(1, ratio)) : 0
  const distance = Number.isFinite(width) ? Math.max(0, width - 1) : 0
  return distance * (rtl ? 1 - progress : progress)
}

export function voicePlaybackTime(positionMs: number): string {
  const seconds = Number.isFinite(positionMs) ? Math.max(0, Math.floor(positionMs / 1000)) : 0
  return `${Math.floor(seconds / 60)}:${(seconds % 60).toString().padStart(2, '0')}`
}

/** 仅缓存已生成的显示URI，让长按焦点复用列表缩略图；不缓存SDK/Service/消息。 */
export class MessageThumbnailCache {
  static readonly shared: MessageThumbnailCache = new MessageThumbnailCache(128)
  private values: Map<string, string> = new Map<string, string>()
  private limit: number
  constructor(limit: number = 128) { this.limit = Math.max(1, limit) }
  get(key: string): string { return this.values.get(key) ?? '' }
  put(key: string, uri: string): void {
    if (!uri) { return }
    this.values.delete(key)
    this.values.set(key, uri)
    if (this.values.size > this.limit) {
      for (const first of this.values.keys()) { this.values.delete(first); break }
    }
  }
  remove(key: string, uri: string): void {
    if (this.values.get(key) === uri) { this.values.delete(key) }
  }
}
