import { MediaPreviewRouteParams } from '../view/MediaPreviewRoute'
import { MessagePageHeader } from '../view/MessagePageHeader'
import { OsEmpty, OsUiState, ChatRouteParams, RouteNames } from '@nimkit-overseas/chat_core_os'
import { MessageState } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'
import { MessageModel } from '../model/MessageModel'
import { MessageRow } from '../view/MessageRow'
import { MessageContentParams } from '../model/MessageRouteParams'
import { showMessageTime } from '../logic/MessageBehavior'
import { MessageTimestamp } from '../view/MessageTimestamp'
import { resolveSavedContent } from '../view/SavedContent'
import { MessagePageTasks } from '../view/MessagePageTasks'

@Builder
export function MergeDetailPageBuilder() { MergeDetailPage() }
@ComponentV2
export struct MergeDetailPage {
  @Local session: ChatSession = new ChatSession('')
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local model?: MessageModel
  private sourceMessageClientId: string = ''
  private stack: NavPathStack = new NavPathStack()
  private pageTasks: MessagePageTasks = new MessagePageTasks()
  private open(model: MessageModel): void {
    if (model.merge) {
      this.stack.pushPathByName(RouteNames.MERGE_DETAIL,
        new MessageContentParams(this.session.conversationId, model.message.messageClientId, this.sourceMessageClientId))
    } else if (model.message.messageType === 1 || model.message.messageType === 3) {
      this.stack.pushPathByName(RouteNames.MEDIA_PREVIEW,
        new MediaPreviewRouteParams(this.session.conversationId, model.message.messageClientId, this.sourceMessageClientId,
          this.model?.message.messageClientId ?? ''))
    } else if (model.message.messageType === 2) { this.state.playAudio(model) }
    else if (model.message.messageType === 6) { this.state.openFile(model) }
    else if (model.message.messageType === 4) { this.state.openLocation(model) }
  }
  private showDate(item: MessageModel): boolean {
    const messages = this.model?.mergeMessages ?? []
    const index = messages.findIndex((model: MessageModel): boolean =>
      model.message.messageClientId === item.message.messageClientId)
    const previous = index > 0 ? messages[index - 1] : undefined
    return showMessageTime(item.message.createTime, previous?.message.createTime)
  }
  private async load(): Promise<void> {
    const model = this.model
    if (!model) { return }
    await this.pageTasks.run(() => this.state.loadMerge(this.session, model), () => {
      if (this.model === model && model.mergeFailed) { this.mergeError() }
    }, () => { if (this.model === model) { this.mergeError() } })
  }
  private mergeError(): void {
    this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_merge_failed') })
    this.stack.pop()
  }
  build() {
    NavDestination() {
      RelativeContainer() {
        if (!this.model || this.model.mergeMessages.length === 0) {
          Column() {
            OsEmpty({ title: this.model?.mergeFailed ? $r('app.string.os_load_failed') : $r('app.string.os_msg_no_messages'),
              loading: this.model?.mergeLoading ?? false, retry: this.model?.mergeFailed ?? false, onRetry: () => { this.load() } })
          }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ top: 68 }).justifyContent(FlexAlign.Center)
        } else {
          List({ space: 4 }) {
            ForEach(this.model.mergeMessages, (item: MessageModel) => {
              ListItem() {
                Column() {
                  if (this.showDate(item)) {
                    MessageTimestamp({ timestamp: item.message.createTime })
                  }
                  MessageRow({ model: item, accountId: this.state.accountId, group: true, receiptVisible: false, historyContent: true,
                    forceIncoming: true,
                    startsAfterTime: this.showDate(item),
                    onOpen: (target: MessageModel) => this.open(target), onLink: (url: string) => { this.state.openLink(url) } })
                }.width('100%')
              }
            }, (item: MessageModel): string => item.message.messageClientId)
          }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).contentStartOffset(68).contentEndOffset(24).scrollBar(BarState.Off)
        }
        Column() { MessagePageHeader({ title: this.model?.merge?.sessionName || $r('app.string.os_msg_chat_history'), onBack: () => this.stack.pop() }) }.id('message-page-navigation').width('100%').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      const params = context.pathInfo.param as MessageContentParams
      this.session = this.state.session(params?.conversationId ?? '')
      this.sourceMessageClientId = params?.sourceMessageClientId || params?.messageClientId || ''
      this.model = resolveSavedContent(this.session, this.state.saved, params?.messageClientId ?? '')
    }).onShown(() => {
      this.pageTasks.show()
      if (this.model && (this.model.mergeMessages.length === 0 || this.model.mergeFailed)) { this.load() }
    }).onHidden(() => this.pageTasks.hide()).onDisAppear(() => this.pageTasks.hide())
  }
}
