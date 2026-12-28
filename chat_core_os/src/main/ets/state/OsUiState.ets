import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { ConfigurationConstant } from '@kit.AbilityKit'
import { OsAppearance, OsLanguage } from '../config/OsAppearance'

/** 只管理本机公共UI偏好，不持有任何NIM Service或业务数据。 */
@ObservedV2
export class OsUiState {
  private static sharedInstance?: OsUiState
  static get shared(): OsUiState {
    if (!OsUiState.sharedInstance) { OsUiState.sharedInstance = new OsUiState() }
    return OsUiState.sharedInstance
  }
  @Trace language: OsLanguage = OsLanguage.English
  @Trace appearance: OsAppearance = OsAppearance.Light
  @Trace directionOverride: string = 'auto'
  @Trace revision: number = 0
  private context?: common.ApplicationContext
  private store?: preferences.Preferences

  @Computed
  get direction(): Direction {
    if (this.directionOverride === 'rtl') { return Direction.Rtl }
    if (this.directionOverride === 'ltr') { return Direction.Ltr }
    return this.language === OsLanguage.Arabic ? Direction.Rtl : Direction.Ltr
  }

  restore(context: common.Context): void {
    this.context = context.getApplicationContext()
    try {
      this.store = preferences.getPreferencesSync(context, { name: 'novachat_ui' })
      const language = this.store.getSync('language', OsLanguage.English) as string
      if (language === OsLanguage.Arabic || language === OsLanguage.Chinese) {
        this.language = language as OsLanguage
      }
      const appearance = this.store.getSync('appearance', OsAppearance.Light) as string
      this.appearance = appearance === OsAppearance.Dark ? OsAppearance.Dark : OsAppearance.Light
    } catch (error) {
      this.store = undefined
      console.warn('NovaChat UI preference restore failed')
    }
  }

  /** 窗口加载完毕后应用，手动模式始终覆盖系统明暗变化。 */
  apply(): void {
    try {
      this.context?.setLanguage(this.language)
      this.context?.setColorMode(this.appearance === OsAppearance.Dark ?
        ConfigurationConstant.ColorMode.COLOR_MODE_DARK : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT)
    } catch (error) {
      console.warn('NovaChat UI configuration apply failed')
    }
    this.revision++
  }

  setLanguage(language: OsLanguage): void {
    this.language = language
    this.persist('language', language)
    this.apply()
  }

  setAppearance(appearance: OsAppearance): void {
    this.appearance = appearance
    this.persist('appearance', appearance)
    this.apply()
  }
  private persist(key: string, value: string): void {
    try {
      this.store?.putSync(key, value)
      this.store?.flush().catch(() => console.warn('NovaChat UI preference save failed'))
    } catch (error) {
      console.warn('NovaChat UI preference save failed')
    }
  }

}
