import { OsEmoji, OsEmojiCatalog } from '@nimkit-overseas/chat_core_os'
import { ComposerDocument, ComposerPart, ComposerEdit } from './ComposerDocument'
import { MentionRange } from '../logic/MentionRanges'

/** 仅桥接原生富文本与真实draft；所有对外光标位置仍是协议字符串的UTF16索引。 */
export class ComposerEditorController {
  readonly native: RichEditorController = new RichEditorController()
  private document: ComposerDocument = new ComposerDocument([])
  private readonly tokens: string[] = OsEmojiCatalog.tokens()
  private ready: boolean = false
  private mutating: boolean = false
  private holdingSelection: boolean = false
  private selectionStart: number = 0
  private selectionEnd: number = 0
  private color: ResourceColor = Color.Black
  private mentions: MentionRange[] = []
  private mentionColor: ResourceColor = Color.Black

  get cursorPosition(): number { return this.selectionEnd }
  get isUpdating(): boolean { return this.mutating }
  get isReady(): boolean { return this.ready }

  attach(text: string, cursor: number, color: ResourceColor): void {
    this.ready = true; this.color = color
    this.render(ComposerDocument.parse(text, this.tokens), cursor, cursor)
  }

  detach(): void { this.ready = false }

  synchronize(text: string, cursor: number): void {
    if (this.ready && text !== this.document.text) {
      this.render(ComposerDocument.parse(text, this.tokens), cursor, cursor)
    }
  }

  setColor(color: ResourceColor): void {
    this.color = color
    this.applySpanStyles()
  }

  /** 保留会话现有范围引用，不复制@业务对象；只在原生编辑器上投影颜色。 */
  setMentions(mentions: MentionRange[], color: ResourceColor): void {
    this.mentions = mentions; this.mentionColor = color
    this.applySpanStyles()
  }

  caretPosition(logicalOffset: number): void {
    const rich = this.document.toRich(logicalOffset, true)
    this.selectionStart = this.document.toLogical(rich); this.selectionEnd = this.selectionStart
    this.holdingSelection = false
    if (this.ready) { this.native.setCaretOffset(rich) }
  }

  stopEditing(): void {
    if (!this.ready) { return }
    const result = this.native.getSelection()
    const selection = result?.selection
    if (selection && selection.length >= 2) { this.selectionChanged(selection[0], selection[1]) }
    this.holdingSelection = true
    this.native.stopEditing()
  }

  editingChanged(editing: boolean): void { this.holdingSelection = !editing }

  selectionChanged(start: number, end: number): number | undefined {
    if (!this.ready || this.mutating || this.holdingSelection || start < 0 || end < 0) {
      return undefined
    }
    this.selectionStart = this.document.toLogical(Math.min(start, end))
    this.selectionEnd = this.document.toLogical(Math.max(start, end))
    return this.selectionEnd
  }

  selectedText(): string { return this.document.text.slice(this.selectionStart, this.selectionEnd) }

  insert(text: string): ComposerEdit {
    const next = this.document.text.slice(0, this.selectionStart) + text + this.document.text.slice(this.selectionEnd)
    const cursor = this.selectionStart + text.length
    this.render(ComposerDocument.parse(next, this.tokens), cursor, cursor)
    return new ComposerEdit(next, cursor)
  }

  /** 表情面板退格：有选区删选区，否则删光标前一个富文本单元，表情图片整体删除。 */
  backspace(): ComposerEdit {
    const start = this.document.toRich(this.selectionStart, true)
    const end = this.document.toRich(this.selectionEnd, true)
    let from = Math.min(start, end)
    let to = Math.max(start, end)
    if (from === to) {
      if (from <= 0) { return new ComposerEdit(this.document.text, this.selectionStart) }
      from -= 1
    }
    const next = this.document.replace(from, to, '')
    this.render(ComposerDocument.parse(next.text, this.tokens), next.cursor, next.cursor)
    return new ComposerEdit(next.text, next.cursor)
  }

  /** 只接收本产品表情图片；相册/未知富文本仍通过现有附件入口发送。 */
  acceptChange(value: RichEditorChangeValue): boolean {
    const accepted = value.replacedSymbolSpans.length === 0 && value.replacedImageSpans.every((span: RichEditorImageSpanResult): boolean =>
      this.emojiForSource(span.valueResourceStr) !== undefined)
    return accepted
  }

  nativeChanged(richCursor?: number): string | undefined {
    if (!this.ready || this.mutating) { return undefined }
    const parts: ComposerPart[] = []
    const spans = this.native.getSpans()
    for (const span of spans) {
      const text = (span as RichEditorTextSpanResult).value
      if (typeof text === 'string') { parts.push(new ComposerPart(text)); continue }
      const emoji = this.emojiForSource((span as RichEditorImageSpanResult).valueResourceStr)
      if (!emoji) { return undefined }
      parts.push(new ComposerPart(emoji.token, true))
    }
    const snapshot = new ComposerDocument(parts)
    const normalized = ComposerDocument.parse(snapshot.text, this.tokens)
    const canNormalize = !this.native.getPreviewText()?.value && normalized.richLength !== snapshot.richLength
    if (snapshot.text === this.document.text && snapshot.richLength === this.document.richLength) {
      if (canNormalize) { this.render(normalized, this.selectionStart, this.selectionEnd) }
      else { this.applySpanStyles() }
      return undefined
    }
    this.document = snapshot
    const offset = richCursor === undefined ? this.native.getCaretOffset() : richCursor
    if (offset >= 0) { this.selectionStart = this.document.toLogical(offset); this.selectionEnd = this.selectionStart }
    // 组合输入期间不重建原生内容；只在token完整提交后转成图片，普通键入不重建。
    if (canNormalize) {
      this.render(normalized, this.selectionStart, this.selectionEnd)
    } else { this.applySpanStyles() }
    return this.document.text
  }

  private emojiForSource(source?: ResourceStr): OsEmoji | undefined {
    if (source === undefined) { return undefined }
    // 与旧nimkit按原生资源路径还原表情的方式一致；media资源返回resource:///<id>.png。
    const resourceId = typeof source === 'string' ? /^resource:\/\/\/(\d+)(?:\.[a-zA-Z0-9]+)?$/.exec(source) : null
    return OsEmojiCatalog.compat().find((emoji: OsEmoji): boolean => {
      if (typeof source === 'string') {
        return typeof emoji.icon === 'string' ? source === emoji.icon :
          resourceId !== null && emoji.icon.id >= 0 && Number(resourceId[1]) === emoji.icon.id
      }
      if (typeof emoji.icon === 'string') { return false }
      return source.id === emoji.icon.id && source.type === emoji.icon.type &&
        (source.id >= 0 || JSON.stringify(source.params) === JSON.stringify(emoji.icon.params))
    })
  }

  private applySpanStyles(): void {
    if (!this.ready || this.native.getPreviewText()?.value) { return }
    const updating = this.mutating
    this.mutating = true
    try {
      if (this.document.richLength > 0) {
        this.native.updateSpanStyle({ start: 0, end: this.document.richLength,
          textStyle: { fontSize: 14, lineHeight: 24, fontColor: this.color } })
        for (const mention of this.mentions) {
          if (mention.start < 0 || mention.end <= mention.start ||
            this.document.text.slice(mention.start, mention.end) !== mention.text) { continue }
          this.native.updateSpanStyle({ start: this.document.toRich(mention.start), end: this.document.toRich(mention.end, true),
            textStyle: { fontColor: this.mentionColor } })
        }
      }
      // 末端@也是普通文字的插入边界，后续键入不继承高亮色。
      this.native.setTypingStyle({ fontSize: 14, lineHeight: 24, fontColor: this.color })
    } finally { this.mutating = updating }
  }

  private render(document: ComposerDocument, start: number, end: number): void {
    this.document = document
    this.selectionStart = document.toLogical(document.toRich(start, true))
    this.selectionEnd = document.toLogical(document.toRich(end, true))
    if (!this.ready) { return }
    this.mutating = true
    try {
      this.native.deleteSpans()
      this.native.setTypingStyle({ fontSize: 14, lineHeight: 24, fontColor: this.color })
      for (const part of document.parts) {
        const emoji = part.image ? OsEmojiCatalog.fromToken(part.text) : undefined
        if (emoji) {
          this.native.addImageSpan(emoji.icon, { imageStyle: { size: [20, 20], verticalAlign: ImageSpanAlignment.CENTER } })
        } else {
          this.native.addTextSpan(part.text, { style: { fontSize: 14, lineHeight: 24, fontColor: this.color },
            paragraphStyle: { textAlign: TextAlign.Start } })
        }
      }
      if (this.selectionStart === this.selectionEnd) { this.native.setCaretOffset(document.toRich(this.selectionEnd)) }
      else { this.native.setSelection(document.toRich(this.selectionStart), document.toRich(this.selectionEnd), { menuPolicy: MenuPolicy.HIDE }) }
      this.applySpanStyles()
    } finally { this.mutating = false }
  }
}
