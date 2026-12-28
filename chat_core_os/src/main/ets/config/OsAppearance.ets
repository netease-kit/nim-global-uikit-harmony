/** NovaChat 只有两种手动外观，不提供系统跟随选项。 */
export enum OsAppearance {
  Light = 'light',
  Dark = 'dark'
}

/** 英文同时作为缺失文案的资源回退语言。 */
export enum OsLanguage {
  English = 'en',
  Arabic = 'ar',
  Chinese = 'zh-CN'
}

export const OS_LANGUAGE_ORDER: OsLanguage[] = [
  OsLanguage.English,
  OsLanguage.Arabic,
  OsLanguage.Chinese
]
