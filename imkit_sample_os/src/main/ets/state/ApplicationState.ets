/** 应用级导航输入；不转发业务事件或持SDK引用。 */
@ObservedV2
export class ApplicationState {
  private static sharedInstance?: ApplicationState
  static get shared(): ApplicationState {
    if (!ApplicationState.sharedInstance) { ApplicationState.sharedInstance = new ApplicationState() }
    return ApplicationState.sharedInstance
  }
  @Trace pendingConversationId: string = ''
  @Trace pendingAccountId: string = ''
  @Trace pendingSessionType: string = ''
  @Trace pendingSessionId: string = ''
  @Trace foreground: boolean = true
}
