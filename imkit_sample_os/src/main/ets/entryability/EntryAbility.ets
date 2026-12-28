import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit'
import { window, KeyboardAvoidMode } from '@kit.ArkUI'
import { ChatCore, OsUiState } from '@nimkit-overseas/chat_core_os'
import { AppConfig } from '../config/AppConfig'
import { CallIntegration } from '../call/CallIntegration'
import { MessageNotifications } from '../state/MessageNotifications'
import { SessionState } from '../auth/SessionState'
import { MessageState, MessagePlatform } from '@nimkit-overseas/message_ui_os'
import { ApplicationState } from '../state/ApplicationState'
import { WindowAppearance } from '../view/WindowAppearance'

interface PushJumpData { sessionType?: string; sessionId?: string; accountId?: string }

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    OsUiState.shared.restore(this.context)
    if (AppConfig.appKey.length > 0) {
      ChatCore.initialize(this.context, { appKey: AppConfig.appKey,
        localConversation: AppConfig.localConversation, pushCertificate: AppConfig.pushCertificate, debug: true })
    }
    SessionState.shared.onLoggedIn = async (credential, isCurrent) => {
      await MessageNotifications.attach(this.context)
      MessageState.attach(this.context)
      MessageState.shared.platform = MessagePlatform.create(this.context, MessageState.shared)
      if (!isCurrent()) { MessageState.detach(); return }
      await CallIntegration.login(this.context, credential)
    }
    SessionState.shared.onLoggedOut = async () => {
      MessageState.detach()
      await MessageNotifications.detach()
      await CallIntegration.logout()
    }
    this.acceptWant(want)
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void { this.acceptWant(want) }

  private acceptWant(want: Want): void {
    const params = want.parameters
    if (!params) { return }
    const state = ApplicationState.shared
    const accountId = params['accountId']
    state.pendingAccountId = typeof accountId === 'string' ? accountId : ''
    const id = params['conversationId']
    if (typeof id === 'string' && id.length > 0) {
      state.pendingSessionId = ''
      state.pendingSessionType = ''
      state.pendingConversationId = id
      return
    }
    let target: PushJumpData = {}
    if (typeof params['sessionType'] === 'string' && typeof params['sessionId'] === 'string') {
      target = { sessionType: params['sessionType'] as string, sessionId: params['sessionId'] as string }
    } else if (typeof params['data'] === 'string') {
      try { target = JSON.parse(params['data'] as string) as PushJumpData } catch (error) { return }
    }
    if ((target.sessionType === 'p2p' || target.sessionType === 'team') && target.sessionId) {
      state.pendingConversationId = ''
      state.pendingAccountId = target.accountId ?? state.pendingAccountId
      state.pendingSessionType = target.sessionType
      state.pendingSessionId = target.sessionId
    }
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    WindowAppearance.install(stage.getMainWindowSync())
    stage.loadContent('pages/Index', (error) => {
      if (error.code) { console.error('NovaChat page load failed'); return }
      stage.getMainWindowSync().getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
      OsUiState.shared.apply()
      WindowAppearance.apply()
    })
  }

  onWindowStageDestroy(): void { WindowAppearance.release() }

  onForeground(): void { ApplicationState.shared.foreground = true; MessagePlatform.setForeground(true) }
  onBackground(): void { ApplicationState.shared.foreground = false; MessagePlatform.setForeground(false) }
}
