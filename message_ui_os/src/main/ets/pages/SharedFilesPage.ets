import { messageSceneTitle } from '../view/MessagePresentation'
import { MessagePageHeader } from '../view/MessagePageHeader'
import { OsIcon, OsEmpty, OsUiState, RouteNames, ChatRouteParams } from '@nimkit-overseas/chat_core_os'
import { MessageState } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'
import { MessageModel } from '../model/MessageModel'
import { navigateToMessage } from '../navigation/MessageNavigation'
import { LocateMessageSheet } from '../view/LocateMessageSheet'
import { MessagePageTasks } from '../view/MessagePageTasks'
import { fileSize, messageDate } from '../logic/MessageText'
import { fileMessageIcon } from '../logic/FileTypeIcon'

@Builder
export function SharedFilesPageBuilder() { SharedFilesPage() }
@ComponentV2
export struct SharedFilesPage {
  @Local session: ChatSession = new ChatSession('')
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local locateTarget?: MessageModel
  @Local sharing: boolean = false
  private pageTasks: MessagePageTasks = new MessagePageTasks()
  private stack: NavPathStack = new NavPathStack()
  private async share(model: MessageModel): Promise<void> {
    if (this.sharing) { return }
    await this.pageTasks.run(async () => {
      this.sharing = true
      if (!this.state.platform.shareFile) { throw new Error('File sharing unavailable') }
      await this.state.platform.shareFile(model)
    }, () => { this.sharing = false }, () => {
      this.sharing = false
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_action_failed') })
    })
  }
  private preview(model: MessageModel): void {
    this.state.openFile(model).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_action_failed') })
    })
  }
  private files(): MessageModel[] {
    return this.session.files.filter((item: MessageModel): boolean => item.message.messageType === 6)
      .sort((a: MessageModel, b: MessageModel): number => b.message.createTime - a.message.createTime)
  }
  build() {
    NavDestination() {
      RelativeContainer() {
        if (this.files().length === 0) {
          Column() {
            OsEmpty({ title: this.session.localSearchFailed ? $r('app.string.os_load_failed') : $r('app.string.os_msg_no_files'),
              loading: this.session.localSearchLoading, retry: this.session.localSearchFailed,
              onRetry: () => { this.state.searchLocalFiles(this.session) } })
          }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ top: 68 }).justifyContent(FlexAlign.Center)
        } else {
          List({ space: 12 }) {
            ForEach(this.files(), (model: MessageModel) => {
              ListItem() {
                Column({ space: 14 }) {
                  Row({ space: 12 }) {
                    Row({ space: 12 }) {
                      Image(fileMessageIcon(model.file?.name, model.file?.ext))
                        .width(36).height(36).objectFit(ImageFit.Contain).draggable(false)
                      Column({ space: 5 }) {
                        Text(model.file?.name || $r('app.string.os_msg_file')).fontSize(14).fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.os_text_primary')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(fileSize(model.file?.size ?? 0)).fontSize(12).fontColor($r('app.color.os_text_secondary'))
                      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                      if (model.transferProgress > 0 && model.transferProgress < 100) {
                        Progress({ value: model.transferProgress, type: ProgressType.Ring }).width(26).height(26)
                      } else { OsIcon({ source: $r('app.media.os_download'), iconSize: 22, tint: $r('app.color.os_text_primary') }) }
                    }.direction(this.ui.direction).layoutWeight(1).onClick(() => this.preview(model))
                    Button({ type: ButtonType.Circle }) {
                      OsIcon({ source: $r('app.media.os_share'), iconSize: 20, tint: $r('app.color.os_text_primary') })
                    }.width(34).height(34).backgroundColor(Color.Transparent).enabled(!this.sharing && this.state.platform.shareFile !== undefined)
                      .accessibilityText($r('app.string.os_msg_share'))
                      .onClick(() => this.share(model))
                  }.direction(this.ui.direction).width('100%')
                  Row() {
                    Text(model.senderName).direction(this.ui.direction).textAlign(TextAlign.Start).fontSize(12).fontColor($r('app.color.os_text_secondary')).layoutWeight(1).maxLines(1)
                    Text(messageDate(model.message.createTime, this.ui.language)).fontSize(12).fontColor($r('app.color.os_text_tertiary'))
                      .direction(this.ui.language === 'ar' ? Direction.Rtl : Direction.Ltr)
                      .maxLines(1).constraintSize({ maxWidth: 88 }).textOverflow({ overflow: TextOverflow.Ellipsis })
                  }.direction(this.ui.direction).width('100%').onClick(() => this.preview(model))
                }.width('100%').padding(16).borderRadius(22).backgroundColor($r('app.color.os_surface'))
                  .gesture(LongPressGesture({ duration: 500 }).onAction(() => { this.locateTarget = model }))
              }
            }, (model: MessageModel): string => model.message.messageClientId)
          }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ left: 14, right: 14 }).contentStartOffset(82).contentEndOffset(24).scrollBar(BarState.Off)
            .onReachEnd(() => { if (this.session.filesHasMore && !this.session.filesLoadingMore) { this.state.loadMoreLocalFiles(this.session) } })
        }
        Column() { MessagePageHeader({ title: $r('app.string.os_msg_shared_files'), caption: messageSceneTitle(this.session.title, this.session.conversationId), onBack: () => this.stack.pop() }) }.id('message-page-navigation').width('100%').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        if (this.locateTarget) {
          LocateMessageSheet({ onClose: () => { this.locateTarget = undefined }, onLocate: () => {
            const id = this.locateTarget?.message.messageClientId ?? ''
            this.locateTarget = undefined
            navigateToMessage(this.stack, this.session, id)
          } })
        }
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      const params = context.pathInfo.param as ChatRouteParams
      this.session = this.state.session(params?.conversationId ?? '')
      this.state.searchLocalFiles(this.session)
    }).onShown(() => { this.pageTasks.show(); this.sharing = false })
      .onHidden(() => this.pageTasks.hide())
      .onDisAppear(() => this.pageTasks.hide())
      .onBackPressed(() => { if (this.locateTarget) { this.locateTarget = undefined; return true }; return false })
  }
}
