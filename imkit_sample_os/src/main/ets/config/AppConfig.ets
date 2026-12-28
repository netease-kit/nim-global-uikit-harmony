/** 发布前将 appKey 改为 ''；accountId/token 预填时自动登录，否则进入账号登录页。 */
export class AppConfig {
  /** 必填配置：appKey、accountId、token；发布前将 appKey 改为 ''，accountId/token 留空时进入登录页。 */
  static readonly appKey: string = ''
  static readonly accountId: string = ''
  static readonly token: string = ''
  /** 可选配置：testServer、localConversation、callsEnabled、debugDirectionControl、pushCertificate。 */
  static readonly testServer: boolean = true
  static readonly localConversation: boolean = true
  static readonly callsEnabled: boolean = true
  static readonly debugDirectionControl: boolean = true
  static readonly pushCertificate: string = 'DEMO_HMOS_PUSH_NEW'
}
