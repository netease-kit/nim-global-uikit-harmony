import { ContactSectionRow } from './ContactSectionRows'

// Platform capabilities are injected so the projection has no SDK or native dependency.
export interface ContactIndexAdapter {
  diagnostics: string[]
  arabicLabels: string[]
  hanAvailable: boolean
  latinAvailable: boolean
  normalize(text: string): string
  isLetter(character: string): boolean
  isHan(character: string): boolean
  latinKey(text: string): string
  arabicSection(text: string): string
  compare(locale: string, variant: boolean, left: string, right: string): number
}

export function contactIndexLocale(locale: string): string {
  const language = locale.toLowerCase().split(/[-_]/)[0]
  return language === 'ar' ? 'ar' : language === 'zh' ? 'zh-CN' : 'en'
}

function firstCharacter(text: string): string {
  const point = text.codePointAt(0)
  return point === undefined ? '' : String.fromCodePoint(point)
}

export function contactIndexArabicLetter(character: string): boolean {
  const point = character.codePointAt(0) ?? 0
  return (point >= 0x0600 && point <= 0x06ff) || (point >= 0x0750 && point <= 0x077f) ||
    (point >= 0x0870 && point <= 0x089f) || (point >= 0x08a0 && point <= 0x08ff) ||
    (point >= 0xfb50 && point <= 0xfdff) || (point >= 0xfe70 && point <= 0xfeff) ||
    (point >= 0x1ee00 && point <= 0x1eeff)
}

// Bounded UI-only derived text; never retains an SDK entity or account ID.
class ContactIndexName {
  readonly normalizedName: string
  readonly latinSortKey: string
  readonly section: string
  readonly diagnostic: string
  constructor(normalizedName: string, latinSortKey: string, section: string, diagnostic: string) {
    this.normalizedName = normalizedName
    this.latinSortKey = latinSortKey
    this.section = section
    this.diagnostic = diagnostic
  }
}

class ContactIndexEntry<T> {
  readonly item: T
  readonly accountId: string
  readonly normalizedName: string
  readonly latinSortKey: string
  readonly section: string
  readonly rank: number
  constructor(item: T, accountId: string, normalizedName: string, latinSortKey: string, section: string, rank: number) {
    this.item = item
    this.accountId = accountId
    this.normalizedName = normalizedName
    this.latinSortKey = latinSortKey
    this.section = section
    this.rank = rank
  }
}

export class ContactIndexSnapshot<T> {
  readonly items: T[] = []
  readonly rows: ContactSectionRow<T>[] = []
  readonly rail: string[] = []
  readonly sectionById: Map<string, string> = new Map()
  readonly firstRowBySection: Map<string, number> = new Map()
  readonly diagnostics: string[]
  readonly complete: boolean

  constructor(entries: ContactIndexEntry<T>[], diagnostics: string[]) {
    entries.forEach((entry: ContactIndexEntry<T>, index: number) => {
      const startsSection = !this.firstRowBySection.has(entry.section)
      this.items.push(entry.item)
      this.rows.push(new ContactSectionRow(entry.item, entry.section, startsSection))
      this.sectionById.set(entry.accountId, entry.section)
      if (startsSection) {
        this.rail.push(entry.section)
        this.firstRowBySection.set(entry.section, index)
      }
    })
    this.diagnostics = diagnostics.slice()
    this.complete = diagnostics.length === 0
  }

  // Callers supply their own fixed-entry count (contacts use 4 or 0 while filtering; pickers use 0).
  jumpIndex(section: string, fixedEntryCount: number = 0): number {
    const index = this.firstRowBySection.get(section)
    return index === undefined ? -1 : index + fixedEntryCount
  }
}

export class ContactIndexStrategy {
  readonly locale: string
  readonly labels: string[]
  private ranks: Map<string, number> = new Map()
  private adapter: ContactIndexAdapter
  private nameCache: Map<string, ContactIndexName> = new Map()

  constructor(locale: string, adapter: ContactIndexAdapter) {
    this.locale = contactIndexLocale(locale)
    this.adapter = adapter
    const latinLabels = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')
    this.labels = this.locale === 'ar' ? adapter.arabicLabels.concat(latinLabels) : latinLabels.concat(adapter.arabicLabels)
    this.labels.push('#')
    this.labels.forEach((label: string, rank: number) => this.ranks.set(label, rank))
  }

  private indexName(displayName: string): ContactIndexName {
    const cached = this.nameCache.get(displayName)
    if (cached) return cached
    // Strip only leading whitespace/format controls on the derived value; display names stay untouched.
    const normalized = this.adapter.normalize(displayName).trim()
      .replace(/^[\s\uFEFF\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]+/, '').trim()
    const first = firstCharacter(normalized)
    let section = '#'
    let latinKey = normalized
    let diagnostic = ''
    if (first && this.adapter.isLetter(first)) {
      if (contactIndexArabicLetter(first)) {
        const nativeSection = this.adapter.arabicSection(normalized)
        if (this.ranks.has(nativeSection) && this.adapter.arabicLabels.includes(nativeSection)) {
          section = nativeSection
        } else if (this.adapter.arabicLabels.length > 0) {
          diagnostic = 'arabic-index-unresolved'
        }
      } else if (!this.adapter.isHan(first)) {
        latinKey = this.adapter.latinKey(normalized)
        const initial = firstCharacter(latinKey).toUpperCase()
        if (/^[A-Z]$/.test(initial)) section = initial
      }
    }
    const derived = new ContactIndexName(normalized, latinKey, section, diagnostic)
    if (this.nameCache.size >= 8192) {
      // Map iteration is insertion ordered; remove one oldest name without scanning the cache.
      for (const oldest of this.nameCache.keys()) {
        this.nameCache.delete(oldest)
        break
      }
    }
    this.nameCache.set(displayName, derived)
    return derived
  }

  project<T>(items: T[], nameOf: (item: T) => string, idOf: (item: T) => string): ContactIndexSnapshot<T> {
    const diagnostics: Set<string> = new Set()
    const entries = items.map((item: T) => {
      const accountId = idOf(item)
      const name = this.indexName(nameOf(item))
      if (name.diagnostic) diagnostics.add(name.diagnostic)
      return new ContactIndexEntry(item, accountId, name.normalizedName, name.latinSortKey, name.section,
        this.ranks.get(name.section) ?? this.labels.length - 1)
    })
    entries.sort((left: ContactIndexEntry<T>, right: ContactIndexEntry<T>) => {
      if (left.rank !== right.rank) return left.rank - right.rank
      const latin = /^[A-Z]$/.test(left.section)
      const locale = latin ? 'en' : left.section === '#' ? this.locale : 'ar'
      const compared = this.adapter.compare(locale, false,
        latin ? left.latinSortKey : left.normalizedName, latin ? right.latinSortKey : right.normalizedName)
      if (compared !== 0) return compared
      const variant = this.adapter.compare(locale, true, left.normalizedName, right.normalizedName)
      if (variant !== 0) return variant
      return left.accountId < right.accountId ? -1 : left.accountId > right.accountId ? 1 : 0
    })
    this.adapter.diagnostics.forEach((issue: string) => diagnostics.add(issue))
    return new ContactIndexSnapshot(entries, Array.from(diagnostics))
  }
}
