import { common } from '@kit.AbilityKit'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { AccountAuth, AccountLoginResult } from './AccountAuth'
import { isCredentialValid } from './AuthValidation'
import { AppConfig } from '../config/AppConfig'

/** 应用鉴权编排；SDK只经Core单例访问，不持有Service。 */
@ObservedV2
export class SessionState {
  private static sharedInstance?: SessionState
  static get shared(): SessionState {
    if (!SessionState.sharedInstance) { SessionState.sharedInstance = new SessionState() }
    return SessionState.sharedInstance
  }
  @Trace ready: boolean = false
  @Trace busy: boolean = false
  @Trace failed: boolean = false
  @Trace accountId: string = ''
  private generation: number = 0
  private loginTask?: Promise<void>
  private cleanupTask?: Promise<void>
  onLoggedIn: ((credential: AccountLoginResult, isCurrent: () => boolean) => Promise<void>) | undefined = undefined
  onLoggedOut: (() => Promise<void>) | undefined = undefined

  async restore(context: common.Context): Promise<void> {
    if (this.ready || this.busy) { return }
    const configured: AccountLoginResult = { imAccid: AppConfig.accountId, imToken: AppConfig.token }
    const credential: AccountLoginResult | undefined = isCredentialValid(configured) ?
      configured : AccountAuth.restore(context)
    if (!credential) { return }
    try { await this.login(context, credential) } catch (error) { this.failed = true }
  }

  login(context: common.Context, credential: AccountLoginResult): Promise<void> {
    if (this.busy) { return Promise.reject(new Error('Authentication is busy')) }
    const generation = ++this.generation
    this.busy = true
    this.failed = false
    const task = this.performLogin(context, credential, generation).finally(() => {
      if (this.loginTask === task) { this.loginTask = undefined }
      if (generation === this.generation) { this.busy = false }
    })
    this.loginTask = task
    return task
  }

  private async performLogin(context: common.Context, credential: AccountLoginResult, generation: number): Promise<void> {
    try {
      console.info('NovaChatSession', 'sdkLogin:start')
      await ChatCore.sdk.loginService.login(credential.imAccid, credential.imToken)
      console.info('NovaChatSession', 'sdkLogin:success')
      if (generation !== this.generation || ChatCore.loginState.kicked) {
        throw new Error('Authentication invalidated')
      }
      await AccountAuth.save(context, credential)
      if (generation !== this.generation || ChatCore.loginState.kicked) {
        throw new Error('Authentication invalidated')
      }
      this.accountId = credential.imAccid
      this.ready = true
      console.info('NovaChatSession', 'ready:true')
      try { await this.onLoggedIn?.(credential, () => generation === this.generation && !ChatCore.loginState.kicked) } catch (error) { console.warn('NovaChat optional startup failed') }
    } catch (error) {
      if (generation === this.generation) {
        console.error('NovaChatSession', 'login:failed')
        this.failed = true
        this.ready = false
        this.accountId = ''
        try { await ChatCore.sdk.loginService.logout() } catch (rollbackError) {
          console.warn('NovaChat login rollback failed')
        }
        try { await AccountAuth.clear(context) } catch (clearError) {
          console.warn('NovaChat credential rollback failed')
        }
      }
      throw error as Error
    }
  }

  /** 踢出和凭据失效共用入口；立即撤销内存资格，再清理可选能力和恢复凭据。 */
  invalidate(context: common.Context): Promise<void> {
    if (this.cleanupTask) { return this.cleanupTask }
    this.generation++
    this.ready = false
    this.accountId = ''
    this.busy = true
    const loginTask = this.loginTask
    const task = this.cleanupInvalidSession(context, loginTask).finally(() => {
      this.cleanupTask = undefined
      this.busy = false
    })
    this.cleanupTask = task
    return task
  }

  private async cleanupInvalidSession(context: common.Context, loginTask?: Promise<void>): Promise<void> {
    try { await loginTask } catch (error) {}
    try { await this.onLoggedOut?.() } catch (error) { console.warn('NovaChat optional cleanup failed') }
    try { await AccountAuth.clear(context) } catch (error) {
      this.failed = true
      console.warn('NovaChat credential invalidation failed')
    }
  }

  async logout(context: common.Context): Promise<void> {
    if (this.busy) { throw new Error('Authentication is busy') }
    this.busy = true
    ++this.generation
    let loggedOut = false
    try {
      await ChatCore.sdk.loginService.logout()
      loggedOut = true
      try { await this.onLoggedOut?.() } catch (error) { console.warn('NovaChat optional cleanup failed') }
      await AccountAuth.clear(context)
    } finally {
      if (loggedOut) { this.ready = false; this.accountId = '' }
      this.busy = false
    }
  }
}
