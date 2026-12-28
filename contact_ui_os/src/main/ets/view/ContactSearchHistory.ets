import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'

/** 仅保存被有效结果消费的关键词；应用/账号/搜索用途隔离，不保存SDK数据。 */
export class ContactSearchHistory {
  terms: string[] = []
  private store?: preferences.Preferences
  private key: string = ''
  restore(context: common.Context, appKey: string, accountId: string, scope: string): void {
    this.terms = []; this.store = undefined
    this.key = appKey && accountId ? JSON.stringify([appKey, accountId, scope]) : ''
    if (!this.key) { return }
    try {
      this.store = preferences.getPreferencesSync(context, { name: 'novachat_contact_search' })
      const terms = this.store.getSync(this.key, []) as string[]
      if (Array.isArray(terms)) {
        terms.slice().reverse().forEach((term: string) => { if (typeof term === 'string') { this.insert(term) } })
      }
    } catch (_) { console.warn('NovaChat contact search history unavailable') }
  }
  private insert(value: string): void {
    const term = value.trim()
    if (!term) { return }
    this.terms = [term].concat(this.terms.filter(item => item.toLowerCase() !== term.toLowerCase())).slice(0, 10)
  }
  remember(value: string): void { this.insert(value); this.save() }
  remove(value: string): void { this.terms = this.terms.filter(term => term !== value); this.save() }
  clear(): void { this.terms = []; this.save() }
  private save(): void {
    if (!this.key) { return }
    try { this.store?.putSync(this.key, this.terms); this.store?.flush().catch(() => {}) }
    catch (_) { console.warn('NovaChat contact search history save failed') }
  }
}
