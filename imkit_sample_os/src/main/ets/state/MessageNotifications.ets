import { common, wantAgent } from '@kit.AbilityKit'
import { notificationManager } from '@kit.NotificationKit'
import { NotificationTone } from './NotificationTone'
import { audio } from '@kit.AudioKit'
import { vibrator } from '@kit.SensorServiceKit'
import { V2NIMMessage, V2NIMConversationType, V2NIMTeamType, V2NIMP2PMessageMuteMode,
  V2NIMTeamMessageMuteMode } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { ApplicationState } from './ApplicationState'
import { NotificationSettings } from './NotificationSettings'

/** Sample系统装配；消息监听与SDK直接交互，不成为业务请求代理。 */
export class MessageNotifications {
  private static attached: boolean = false
  private static context?: common.Context
  private static generation: number = 0
  private static notificationId: number = 0
  private static lastAlert: number = 0
  private static tone?: NotificationTone
  private static soundTask: Promise<void> = Promise.resolve()
  private static accountId: string = ''

  static async attach(context: common.Context): Promise<void> {
    await MessageNotifications.detach()
    MessageNotifications.context = context
    MessageNotifications.accountId = ChatCore.sdk.loginService.getLoginUser() ?? ''
    MessageNotifications.attached = true
    ChatCore.sdk.messageService?.on('onReceiveMessages', MessageNotifications.onMessages)
    await NotificationSettings.shared.load(context)
    try {
      if (!await notificationManager.isNotificationEnabled()) {
        await notificationManager.requestEnableNotification(context as common.UIAbilityContext)
      }
    } catch (error) { console.warn('NovaChat notifications unavailable') }
  }

  static async detach(): Promise<void> {
    ++MessageNotifications.generation
    NotificationSettings.shared.invalidate()
    if (MessageNotifications.attached) {
      ChatCore.sdk.messageService?.off('onReceiveMessages', MessageNotifications.onMessages)
    }
    MessageNotifications.attached = false
    MessageNotifications.accountId = ''
    try { await notificationManager.cancelAll() } catch (error) {}
    const previous = MessageNotifications.soundTask
    MessageNotifications.soundTask = previous.catch(() => {}).then(async (): Promise<void> => {
      await MessageNotifications.tone?.stop()
      MessageNotifications.tone = undefined
    })
    await MessageNotifications.soundTask
  }

  private static onMessages = (messages: V2NIMMessage[]): void => {
    MessageNotifications.receive(messages).catch(() => console.warn('NovaChat notification failed'))
  }

  private static async muted(message: V2NIMMessage): Promise<boolean> {
    const id = ChatCore.sdk.conversationIdUtil.parseConversationTargetId(message.conversationId)
    if (message.conversationType === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_P2P) {
      return await ChatCore.sdk.settingService?.getP2PMessageMuteMode(id) ===
        V2NIMP2PMessageMuteMode.V2NIM_P2P_MESSAGE_MUTE_MODE_ON
    }
    const type = message.conversationType === V2NIMConversationType.V2NIM_CONVERSATION_TYPE_SUPER_TEAM ?
      V2NIMTeamType.V2NIM_TEAM_TYPE_SUPER : V2NIMTeamType.V2NIM_TEAM_TYPE_NORMAL
    return await ChatCore.sdk.settingService?.getTeamMessageMuteMode(id, type) ===
      V2NIMTeamMessageMuteMode.V2NIM_TEAM_MESSAGE_MUTE_MODE_ON
  }

  private static async receive(messages: V2NIMMessage[]): Promise<void> {
    const generation = MessageNotifications.generation
    const settings = NotificationSettings.shared
    if (!MessageNotifications.attached || !settings.enabled || !await notificationManager.isNotificationEnabled()) { return }
    const eligible: V2NIMMessage[] = []
    for (const message of messages) {
      if (message.isSelf || message.messageConfig?.unreadEnabled === false) { continue }
      if (!await MessageNotifications.muted(message)) { eligible.push(message) }
    }
    if (eligible.length === 0 || generation !== MessageNotifications.generation) { return }
    if (ApplicationState.shared.foreground) {
      if (Date.now() - MessageNotifications.lastAlert < 1000) { return }
      const volume = await audio.getAudioManager().getVolumeManager().getVolumeGroupManager(audio.DEFAULT_VOLUME_GROUP_ID)
      const mode = await volume.getRingerMode()
      if (generation !== MessageNotifications.generation || mode === audio.AudioRingMode.RINGER_MODE_SILENT) { return }
      MessageNotifications.lastAlert = Date.now()
      if (settings.vibration) {
        vibrator.startVibration({ type: 'time', duration: 200 }, { id: 0, usage: 'notification' }).catch(() => {})
      }
      if (settings.sound && mode !== audio.AudioRingMode.RINGER_MODE_VIBRATE) { await MessageNotifications.ring(generation) }
      return
    }
    const message = eligible[eligible.length - 1]
    await MessageNotifications.publish(message, generation)
  }

  private static ring(generation: number): Promise<void> {
    const task = MessageNotifications.soundTask.catch(() => {}).then(async (): Promise<void> => {
      await MessageNotifications.tone?.stop()
      MessageNotifications.tone = undefined
      if (generation !== MessageNotifications.generation || !MessageNotifications.context) { return }
      const tone = new NotificationTone(MessageNotifications.context)
      MessageNotifications.tone = tone
      await tone.start()
    })
    MessageNotifications.soundTask = task
    return task
  }

  private static async publish(message: V2NIMMessage, generation: number): Promise<void> {
    if (!MessageNotifications.context) { return }
    const context = MessageNotifications.context
    const agent = await wantAgent.getWantAgent({ wants: [{ bundleName: context.applicationInfo.name,
      abilityName: 'EntryAbility', parameters: { conversationId: message.conversationId, accountId: MessageNotifications.accountId } }],
      actionType: wantAgent.OperationType.START_ABILITY, requestCode: ++MessageNotifications.notificationId,
      wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG] })
    if (generation !== MessageNotifications.generation) { return }
    const title = context.resourceManager.getStringSync($r('app.string.os_app_name').id)
    const text = NotificationSettings.shared.preview ? (message.text ||
      context.resourceManager.getStringSync($r('app.string.os_new_message').id)) :
      context.resourceManager.getStringSync($r('app.string.os_new_message').id)
    // API17系统通知渠道的声音/振动由系统通知设置管理；前台提示严格消费应用声音/振动开关。
    await notificationManager.publish({ id: MessageNotifications.notificationId,
      notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      content: { notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: title, text: text } }, wantAgent: agent })
  }
}
