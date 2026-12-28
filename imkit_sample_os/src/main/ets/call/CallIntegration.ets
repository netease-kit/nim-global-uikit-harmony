import { common } from '@kit.AbilityKit'
import { promptAction } from '@kit.ArkUI'
import { NECallParam, NECallPushConfig, NECallType, NESetupConfig } from '@yunxin/callkit'
import { NECallUI } from '@yunxin/callkit_ui'
import { ChatCore, OsCapabilities } from '@nimkit-overseas/chat_core_os'
import { AppConfig } from '../config/AppConfig'
import { AccountLoginResult } from '../auth/AccountAuth'

interface CallClickAction { actionType: number }
interface CallNotification { category: string; clickAction: CallClickAction }
interface CallPayload { notification: CallNotification }
interface CallPushOptions { testMessage: boolean }
interface CallHarmonyField { payload: CallPayload; pushOptions: CallPushOptions }
interface CallPushPayload { harmonyField: CallHarmonyField; harmonyPushType: number }

/** 唯一可选RTC装配文件。删除本目录、入口接线及Sample三项RTC依赖即可剥离。 */
export class CallIntegration {
  private static ready: boolean = false
  private static generation: number = 0
  private static operations: Promise<void> = Promise.resolve()
  static login(context: common.Context, credential: AccountLoginResult): Promise<void> {
    OsCapabilities.callsEnabled = AppConfig.callsEnabled
    OsCapabilities.onCall = undefined
    const generation = ++CallIntegration.generation
    const operation = CallIntegration.operations.catch(() => {}).then(async (): Promise<void> => {
      if (!AppConfig.callsEnabled || generation !== CallIntegration.generation) { return }
      try {
        await NECallUI.getInstance().setupEngine(new NESetupConfig(context, ChatCore.sdk,
          AppConfig.appKey, credential.imAccid))
        if (generation !== CallIntegration.generation) { throw new Error('CallKit startup invalidated') }
        const result = await NECallUI.getInstance().login(AppConfig.appKey, credential.imAccid, credential.imToken)
        if (result.code !== 0 || generation !== CallIntegration.generation) { throw new Error('CallKit login failed') }
        CallIntegration.ready = true
        OsCapabilities.onCall = (accountId: string, video: boolean): void => {
          CallIntegration.call(accountId, video).catch(() => {
            promptAction.showToast({ message: $r('app.string.os_call_failed') })
          })
        }
      } catch (error) {
        CallIntegration.ready = false
        try { await NECallUI.getInstance().logout() } finally { NECallUI.getInstance().releaseEngine() }
        throw error as Error
      }
    })
    CallIntegration.operations = operation
    return operation
  }

  static logout(): Promise<void> {
    ++CallIntegration.generation
    CallIntegration.ready = false
    OsCapabilities.onCall = undefined
    const operation = CallIntegration.operations.catch(() => {}).then(async (): Promise<void> => {
      if (!AppConfig.callsEnabled) { return }
      try { await NECallUI.getInstance().logout() } finally { NECallUI.getInstance().releaseEngine() }
    })
    CallIntegration.operations = operation
    return operation
  }

  private static async call(accountId: string, video: boolean): Promise<void> {
    if (!CallIntegration.ready || !AppConfig.callsEnabled) { throw new Error('CallKit unavailable') }
    const generation = CallIntegration.generation
    const relation = await ChatCore.sdk.friendService?.checkFriend([accountId])
    if (!relation?.[accountId] || generation !== CallIntegration.generation) {
      throw new Error('Friend relationship required')
    }
    const param = new NECallParam(accountId, video ? NECallType.VIDEO : NECallType.AUDIO)
    const push = new NECallPushConfig()
    push.pushEnabled = true
    const resources = getContext().resourceManager
    push.pushTitle = resources.getStringSync($r('app.string.os_incoming_call').id)
    push.pushContent = resources.getStringSync(video ? $r('app.string.os_incoming_video').id :
      $r('app.string.os_incoming_audio').id)
    const payload: CallPushPayload = { harmonyField: { payload: { notification: {
      category: 'IM', clickAction: { actionType: 0 } } }, pushOptions: { testMessage: AppConfig.testServer } },
      harmonyPushType: 0 }
    push.pushPayload = JSON.stringify(payload)
    param.pushConfig = push
    const result = await NECallUI.getInstance().call(param)
    if (result.code !== 0) { throw new Error('CallKit call failed') }
  }
}
