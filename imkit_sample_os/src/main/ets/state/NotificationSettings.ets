import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { ChatCore } from '@nimkit-overseas/chat_core_os'

@ObservedV2
export class NotificationSettings {
  private static sharedInstance?: NotificationSettings
  static get shared(): NotificationSettings {
    if (!NotificationSettings.sharedInstance) { NotificationSettings.sharedInstance = new NotificationSettings() }
    return NotificationSettings.sharedInstance
  }
  @Trace enabled: boolean = true
  @Trace preview: boolean = true
  @Trace sound: boolean = true
  @Trace vibration: boolean = true
  @Trace busy: boolean = false
  @Trace failed: boolean = false
  @Trace loaded: boolean = false
  private store?: preferences.Preferences
  private generation: number = 0

  invalidate(): void {
    this.generation++; this.loaded = false; this.busy = false; this.failed = false
    this.enabled = true; this.preview = true
  }
  async load(context: common.Context): Promise<void> {
    if (this.busy && this.loaded) { return }
    const generation = ++this.generation
    const identity = ChatCore.sdk
    const account = identity.loginService.getLoginUser()
    const current = (): boolean => generation === this.generation && ChatCore.sdk === identity && ChatCore.sdk.loginService.getLoginUser() === account
    this.busy = true; this.loaded = false; this.failed = false
    try {
      this.store = preferences.getPreferencesSync(context, { name: 'novachat_notifications' })
      this.sound = this.store.getSync('sound', true) as boolean
      this.vibration = this.store.getSync('vibration', true) as boolean
      if (!ChatCore.sdk.settingService) { throw new Error('Settings service unavailable') }
      const config = await ChatCore.sdk.settingService.getDndConfig()
      if (!current()) { return }
      this.enabled = !config.dndOn; this.preview = config.showDetail ?? true; this.loaded = true
    } catch (_) { if (current()) { this.failed = true } }
    finally { if (current()) { this.busy = false } }
  }
  private value(key: string): boolean | undefined {
    if (key === 'enabled') { return this.enabled }
    if (key === 'preview') { return this.preview }
    if (key === 'sound') { return this.sound }
    if (key === 'vibration') { return this.vibration }
    return undefined
  }
  private setValue(key: string, value: boolean): void {
    if (key === 'enabled') { this.enabled = value }
    if (key === 'preview') { this.preview = value }
    if (key === 'sound') { this.sound = value }
    if (key === 'vibration') { this.vibration = value }
  }
  async change(key: string, value: boolean): Promise<void> {
    const previous = this.value(key)
    if (previous === undefined || previous === value || this.busy || !this.loaded || !this.store) { return }
    const generation = this.generation
    const identity = ChatCore.sdk
    const account = identity.loginService.getLoginUser()
    const current = (): boolean => generation === this.generation && ChatCore.sdk === identity && ChatCore.sdk.loginService.getLoginUser() === account
    this.busy = true; this.failed = false; this.setValue(key, value)
    try {
      if (key === 'enabled' || key === 'preview') {
        if (!ChatCore.sdk.settingService) { throw new Error('Settings service unavailable') }
        await ChatCore.sdk.settingService.setDndConfig({ dndOn: !this.enabled, showDetail: this.preview,
          fromH: 0, fromM: 0, toH: this.enabled ? 0 : 23, toM: this.enabled ? 0 : 59 })
      } else {
        this.store.putSync(key, value); await this.store.flush()
      }
    } catch (_) {
      if (current()) {
        this.setValue(key, previous); this.failed = true
        if (key === 'sound' || key === 'vibration') {
          this.store.putSync(key, previous); this.store.flush().catch(() => {})
        }
      }
    } finally { if (current()) { this.busy = false } }
  }
}
