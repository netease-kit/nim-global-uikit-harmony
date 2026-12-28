import { resourceManager } from '@kit.LocalizationKit'

let sourceManager: resourceManager.ResourceManager | undefined = undefined
let localizedManager: resourceManager.ResourceManager | undefined = undefined
let localizedLanguage: string = ''

/** 复数规则显式使用应用语言；API10的原生格式化保持0–9，不经Text再次本地化数字。 */
export function osMemberCount(manager: resourceManager.ResourceManager, count: number, language: string): string {
  const locale = language === 'ar' || language === 'zh-CN' ? language : 'en'
  if (!localizedManager || sourceManager !== manager || localizedLanguage !== locale) {
    const configuration = manager.getOverrideConfiguration()
    configuration.locale = locale
    localizedManager = manager.getOverrideResourceManager(configuration)
    sourceManager = manager
    localizedLanguage = locale
  }
  return localizedManager.getPluralStringValueSync($r('app.plural.os_member_count'), count)
}
