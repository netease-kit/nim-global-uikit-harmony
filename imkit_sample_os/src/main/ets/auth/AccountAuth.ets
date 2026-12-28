import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { ImCredential, isCredentialValid } from './AuthValidation'

/** 账号密码登录生成的 SDK 凭据；实测 NIM 直接使用 token 明文，不做 MD5。 */
export interface AccountLoginResult extends ImCredential {
}

/** 账号密码登录与本地凭据持久化。 */
export class AccountAuth {
  private static readonly storeName: string = 'novachat_internal_auth'

  static async credential(account: string, password: string): Promise<AccountLoginResult> {
    return { imAccid: account.trim(), imToken: password }
  }

  static restore(context: common.Context): AccountLoginResult | undefined {
    try {
      const store = preferences.getPreferencesSync(context, { name: AccountAuth.storeName })
      const raw = store.getSync('credential', '') as string
      if (!raw) { return undefined }
      const data = JSON.parse(raw) as AccountLoginResult
      return isCredentialValid(data) ? data : undefined
    } catch (error) { return undefined }
  }

  static async save(context: common.Context, credential: AccountLoginResult): Promise<void> {
    const store = preferences.getPreferencesSync(context, { name: AccountAuth.storeName })
    store.putSync('credential', JSON.stringify(credential))
    await store.flush()
  }

  static async clear(context: common.Context): Promise<void> {
    const store = preferences.getPreferencesSync(context, { name: AccountAuth.storeName })
    store.deleteSync('credential')
    await store.flush()
  }
}
