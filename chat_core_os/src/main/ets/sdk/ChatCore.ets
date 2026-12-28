import { common } from '@kit.AbilityKit'
import { LogLevel, NIMInitializeOptions, NIMInterface, NIMServiceOptions,
  V2NIMKickedOfflineDetail, V2NIMLoginStatus, V2NIMProvidedServiceType } from '@nimsdk/base'
import { NIMSdk } from '@nimsdk/nim'
import { V2NIMMessageServiceImpl } from '@nimsdk/message'
import { V2NIMConversationServiceImpl } from '@nimsdk/conversation'
import { V2NIMLocalConversationServiceImpl } from '@nimsdk/localconversation'
import { V2NIMUserServiceImpl } from '@nimsdk/user'
import { V2NIMFriendServiceImpl } from '@nimsdk/friend'
import { V2NIMTeamServiceImpl } from '@nimsdk/team'
import { V2NIMSearchServiceImpl } from '@nimsdk/search'
import { V2NIMSignallingServiceImpl } from '@nimsdk/signalling'

export interface ChatCoreOptions {
  appKey: string
  localConversation: boolean
  pushCertificate?: string
  debug?: boolean
}

@ObservedV2
export class ImLoginState {
  @Trace status: V2NIMLoginStatus = V2NIMLoginStatus.V2NIM_LOGIN_STATUS_LOGOUT
  @Trace kicked: boolean = false
}

/** 唯一SDK实例所有者。仅暴露SDK本身，不包装业务请求或缓存Service。 */
export class ChatCore {
  private static instance: NIMInterface | undefined = undefined
  private static readonly instanceId: string = 'novachat'
  private static destroyPromise: Promise<void> | undefined = undefined
  static readonly loginState: ImLoginState = new ImLoginState()
  static localConversation: boolean = true
  static appKey: string = ''

  static get sdk(): NIMInterface {
    if (!ChatCore.instance) { throw new Error('NovaChat SDK has not been initialized') }
    return ChatCore.instance
  }

  static initialize(context: common.Context, options: ChatCoreOptions): void {
    if (ChatCore.destroyPromise) { throw new Error('NovaChat SDK destroy is in progress') }
    if (ChatCore.instance) {
      if (ChatCore.appKey !== options.appKey || ChatCore.localConversation !== options.localConversation) {
        throw new Error('NovaChat SDK configuration cannot change before destroy')
      }
      return
    }
    if (options.appKey.length === 0) { throw new Error('NovaChat AppKey is empty') }
    ChatCore.appKey = options.appKey
    ChatCore.localConversation = options.localConversation
    NIMSdk.registerCustomServices(V2NIMProvidedServiceType.V2NIM_PROVIDED_SERVICE_MESSAGE,
      (core, name, config) => new V2NIMMessageServiceImpl(core, name, config), ChatCore.instanceId)
    NIMSdk.registerCustomServices(V2NIMProvidedServiceType.V2NIM_PROVIDED_SERVICE_USER,
      (core, name, config) => new V2NIMUserServiceImpl(core, name, config), ChatCore.instanceId)
    NIMSdk.registerCustomServices(V2NIMProvidedServiceType.V2NIM_PROVIDED_SERVICE_FRIEND,
      (core, name, config) => new V2NIMFriendServiceImpl(core, name, config), ChatCore.instanceId)
    NIMSdk.registerCustomServices(V2NIMProvidedServiceType.V2NIM_PROVIDED_SERVICE_TEAM,
      (core, name, config) => new V2NIMTeamServiceImpl(core, name, config), ChatCore.instanceId)
    NIMSdk.registerCustomServices(V2NIMProvidedServiceType.V2NIM_PROVIDED_SERVICE_SEARCH,
      (core, name, config) => new V2NIMSearchServiceImpl(core, name, config), ChatCore.instanceId)
    NIMSdk.registerCustomServices(V2NIMProvidedServiceType.V2NIM_PROVIDED_SERVICE_SIGNALLING,
      (core, name, config) => new V2NIMSignallingServiceImpl(core, name, config), ChatCore.instanceId)
    if (options.localConversation) {
      NIMSdk.registerCustomServices(V2NIMProvidedServiceType.V2NIM_PROVIDED_SERVICE_LOCAL_CONVERSATION,
        (core, name, config) => new V2NIMLocalConversationServiceImpl(core, name, config), ChatCore.instanceId)
    } else {
      NIMSdk.registerCustomServices(V2NIMProvidedServiceType.V2NIM_PROVIDED_SERVICE_CONVERSATION,
        (core, name, config) => new V2NIMConversationServiceImpl(core, name, config), ChatCore.instanceId)
    }
    const initialize: NIMInitializeOptions = { appkey: options.appKey,
      logLevel: options.debug ? LogLevel.Debug : LogLevel.Warn }
    const services: NIMServiceOptions = {
      loginServiceConfig: { lbsUrls: ['https://lbs.netease.im/lbs/webconf.jsp'], linkUrl: 'weblink.netease.im:443' },
      databaseServiceConfig: { appKey: options.appKey, encrypt: false },
      localConversationServiceConfig: { clearUnreadAfterDeleteConversation: true },
      searchServiceConfig: { searchAccountIdEnabled: true },
      pushServiceConfig: { harmonyCertificateName: options.pushCertificate ?? '' }
    }
    ChatCore.instance = NIMSdk.newInstance(context, initialize, services, ChatCore.instanceId)
    ChatCore.sdk.loginService.on('onLoginStatus', ChatCore.onLoginStatus)
    ChatCore.sdk.loginService.on('onKickedOffline', ChatCore.onKickedOffline)
  }

  private static onLoginStatus = (status: V2NIMLoginStatus): void => {
    ChatCore.loginState.status = status
    if (status === V2NIMLoginStatus.V2NIM_LOGIN_STATUS_LOGINED) { ChatCore.loginState.kicked = false }
  }

  private static onKickedOffline = (_detail: V2NIMKickedOfflineDetail): void => {
    ChatCore.loginState.kicked = true
  }

  static destroy(): Promise<void> {
    if (ChatCore.destroyPromise) { return ChatCore.destroyPromise }
    if (!ChatCore.instance) { return Promise.resolve() }
    ChatCore.sdk.loginService.off('onLoginStatus', ChatCore.onLoginStatus)
    ChatCore.sdk.loginService.off('onKickedOffline', ChatCore.onKickedOffline)
    ChatCore.destroyPromise = NIMSdk.destroyInstance(ChatCore.instanceId).then(() => {
      ChatCore.instance = undefined
      ChatCore.loginState.status = V2NIMLoginStatus.V2NIM_LOGIN_STATUS_LOGOUT
    }).finally(() => { ChatCore.destroyPromise = undefined })
    return ChatCore.destroyPromise
  }
}
