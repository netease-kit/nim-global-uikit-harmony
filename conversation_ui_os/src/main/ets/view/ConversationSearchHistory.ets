import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { conversationRemember } from './ConversationPresentation'

/** 本机展示偏好，按应用和登录账号隔离；不保存联系人或SDK对象。 */
export class ConversationSearchHistory {
  terms: string[] = []
  private store?: preferences.Preferences
  private key: string = ''

  restore(context: common.Context, appKey: string, accountId: string): void {
    this.terms = []
    this.store = undefined
    this.key = appKey && accountId ? JSON.stringify([appKey, accountId]) : ''
    if (!this.key) { return }
    try {
      this.store = preferences.getPreferencesSync(context, { name: 'novachat_search' })
      const stored = this.store.getSync(this.key, []) as string[]
      if (Array.isArray(stored)) {
        stored.slice().reverse().forEach((term: string) => {
          if (typeof term === 'string') { this.terms = conversationRemember(this.terms, term) }
        })
      }
    } catch (_) { console.warn('NovaChat search history restore failed') }
  }

  remember(value: string): void {
    this.terms = conversationRemember(this.terms, value)
    this.save()
  }
  remove(value: string): void {
    this.terms = this.terms.filter((term: string) => term !== value)
    this.save()
  }
  private save(): void {
    if (!this.key) { return }
    try {
      this.store?.putSync(this.key, this.terms)
      this.store?.flush().catch(() => console.warn('NovaChat search history save failed'))
    } catch (_) { console.warn('NovaChat search history save failed') }
  }
}
