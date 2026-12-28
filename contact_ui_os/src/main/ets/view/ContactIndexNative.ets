import { i18n, intl } from '@kit.LocalizationKit'
import { ContactIndexAdapter, ContactIndexStrategy, contactIndexArabicLetter, contactIndexLocale } from './ContactIndex'

// All native instances are created once per strategy, never inside a comparator.
class NativeContactIndexAdapter implements ContactIndexAdapter {
  diagnostics: string[] = []
  arabicLabels: string[] = []
  hanAvailable: boolean = false
  latinAvailable: boolean = false
  private latin: i18n.Transliterator | undefined = undefined
  private normalizer: i18n.Normalizer | undefined = undefined
  private arabic: i18n.IndexUtil | undefined = undefined
  private base: Map<string, intl.Collator> = new Map()
  private variant: Map<string, intl.Collator> = new Map()

  constructor(locale: string) {
    try {
      const ids = i18n.Transliterator.getAvailableIDs()
      if (ids.includes('Latin-ASCII')) {
        try { this.latin = i18n.Transliterator.getInstance('Latin-ASCII') } catch (_) {}
      }
    } catch (_) {}
    this.latinAvailable = this.latin !== undefined
    if (!this.latinAvailable) this.issue('latin-ascii-unavailable')
    try { this.normalizer = i18n.Normalizer.getInstance(i18n.NormalizerMode.NFC) } catch (_) {
      this.issue('nfc-normalizer-unavailable')
    }
    try {
      const index = i18n.getInstance('ar')
      const labels: string[] = []
      index.getIndexList().forEach((label: string) => {
        const point = label.codePointAt(0)
        const first = point === undefined ? '' : String.fromCodePoint(point)
        if (first && contactIndexArabicLetter(first) && this.isLetter(first) && !labels.includes(label)) {
          labels.push(label)
        }
      })
      if (labels.length > 0) {
        this.arabic = index
        this.arabicLabels = labels
      } else this.issue('arabic-index-unavailable')
    } catch (_) { this.issue('arabic-index-unavailable') }
    const locales: Set<string> = new Set(['en', 'ar', locale])
    locales.forEach((language: string) => {
      try {
        this.base.set(language, new intl.Collator(language, { usage: 'sort', sensitivity: 'base', numeric: true }))
        this.variant.set(language, new intl.Collator(language, { usage: 'sort', sensitivity: 'variant', numeric: true }))
      } catch (_) { this.issue('collator-unavailable:' + language) }
    })
  }

  private issue(code: string): void {
    if (!this.diagnostics.includes(code)) this.diagnostics.push(code)
  }

  normalize(text: string): string {
    try { return this.normalizer?.normalize(text) ?? text } catch (_) {
      this.issue('nfc-normalization-failed')
      return text
    }
  }

  isLetter(character: string): boolean {
    // 部分设备的Unicode原生分类仅识别ASCII，使用Ark运行时Unicode属性避免误判。
    return /^\p{L}$/u.test(character)
  }

  isHan(character: string): boolean {
    return /^\p{Script=Han}$/u.test(character)
  }

  latinKey(text: string): string {
    let key = text
    if (this.latin) {
      try { key = this.latin.transform(key) } catch (_) { this.issue('latin-ascii-transform-failed') }
    }
    return key
  }

  arabicSection(text: string): string {
    try { return this.arabic?.getIndex(text) ?? '' } catch (_) {
      this.issue('arabic-index-failed')
      return ''
    }
  }

  compare(locale: string, variant: boolean, left: string, right: string): number {
    const collator = variant ? this.variant.get(locale) : this.base.get(locale)
    if (collator) {
      try { return collator.compare(left, right) } catch (_) { this.issue('collation-failed:' + locale) }
    }
    // Deterministic binary fallback remains visible through diagnostics.
    return left < right ? -1 : left > right ? 1 : 0
  }
}

export function createContactIndexStrategy(locale: string): ContactIndexStrategy {
  const selectedLocale = contactIndexLocale(locale)
  return new ContactIndexStrategy(selectedLocale, new NativeContactIndexAdapter(selectedLocale))
}
