/** 纯展示投影：图片占编辑器一个位置，真实draft仍保留完整表情token与UTF16 @索引。 */
export class ComposerPart {
  text: string
  image: boolean
  constructor(text: string, image: boolean = false) { this.text = text; this.image = image }
}

export class ComposerEdit {
  text: string
  cursor: number
  constructor(text: string, cursor: number) { this.text = text; this.cursor = cursor }
}

export class ComposerDocument {
  readonly parts: ComposerPart[]
  readonly text: string
  readonly richLength: number
  constructor(parts: ComposerPart[]) {
    this.parts = parts
    this.text = parts.map((part: ComposerPart): string => part.text).join('')
    this.richLength = parts.reduce((length: number, part: ComposerPart): number => length + (part.image ? 1 : part.text.length), 0)
  }

  static parse(text: string, tokens: string[]): ComposerDocument {
    const parts: ComposerPart[] = []
    let plainStart = 0
    let offset = 0
    while (offset < text.length) {
      const token = tokens.find((item: string): boolean => text.startsWith(item, offset))
      if (!token) { offset++; continue }
      if (offset > plainStart) { parts.push(new ComposerPart(text.slice(plainStart, offset))) }
      parts.push(new ComposerPart(token, true))
      offset += token.length; plainStart = offset
    }
    if (plainStart < text.length) { parts.push(new ComposerPart(text.slice(plainStart))) }
    return new ComposerDocument(parts)
  }

  toLogical(offset: number): number {
    let remaining = Math.max(0, Math.min(this.richLength, offset))
    let logical = 0
    for (const part of this.parts) {
      const length = part.image ? 1 : part.text.length
      if (remaining <= length) { return logical + (part.image && remaining > 0 ? part.text.length : remaining) }
      remaining -= length; logical += part.text.length
    }
    return this.text.length
  }

  toRich(offset: number, trailing: boolean = false): number {
    let remaining = Math.max(0, Math.min(this.text.length, offset))
    let rich = 0
    for (const part of this.parts) {
      if (remaining <= part.text.length) {
        return rich + (part.image ? (remaining === part.text.length || (remaining > 0 && trailing) ? 1 : 0) : remaining)
      }
      remaining -= part.text.length; rich += part.image ? 1 : part.text.length
    }
    return this.richLength
  }

  replace(start: number, end: number, text: string): ComposerEdit {
    const left = this.toLogical(Math.min(start, end))
    const right = this.toLogical(Math.max(start, end))
    return new ComposerEdit(this.text.slice(0, left) + text + this.text.slice(right), left + text.length)
  }
}
