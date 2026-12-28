/** 交付配置及可裁剪RTC动作口，不是用户设置或SDK Service包装。 */
export class OsCapabilities {
  static callsEnabled: boolean = true
  static onCall: ((accountId: string, video: boolean) => void) | undefined = undefined
}
