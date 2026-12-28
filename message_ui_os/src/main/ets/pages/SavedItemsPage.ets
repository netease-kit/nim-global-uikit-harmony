import { navigateToMessage } from '../navigation/MessageNavigation'
import { MessagePageHeader } from '../view/MessagePageHeader'
import { OsIcon, OsEmpty, OsUiState, RouteNames, ChatRouteParams } from '@nimkit-overseas/chat_core_os'
import { MessageState, SavedMessage } from '../state/MessageState'
import { MessageBody } from '../view/MessageBody'
import { MessageModel } from '../model/MessageModel'
import { openSavedContent, savedSenderName } from '../view/SavedContent'
import { MessagePageTasks } from '../view/MessagePageTasks'
import { messageDate } from '../logic/MessageText'

@Builder
export function SavedItemsPageBuilder() { SavedItemsPage() }
@ComponentV2
export struct SavedItemsPage {
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local contentFailed: boolean = false
  private stack: NavPathStack = new NavPathStack()
  private pageTasks: MessagePageTasks = new MessagePageTasks()
  private remove(item: SavedMessage): void {
    AlertDialog.show({ title: $r('app.string.os_msg_remove_saved'), message: $r('app.string.os_msg_remove_saved_body'),
      primaryButton: { value: $r('app.string.os_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.os_delete'), fontColor: $r('app.color.os_danger'),
        action: () => {
          this.contentFailed = false
          let removed = false
          this.pageTasks.run(async () => { removed = await this.state.removeCollection(item) },
            () => { if (removed) { this.state.loadCollections() } }, () => this.contentError())
        } } })
  }
  private open(item: SavedMessage): void {
    if (!item.message) { return }
    const message = item.message.message
    this.pageTasks.run(() => navigateToMessage(this.stack, this.state.session(message.conversationId), message.messageClientId),
      () => {}, () => this.contentError())
  }
  private async openContent(item: SavedMessage): Promise<void> {
    if (!item.message) { return }
    const model = item.message
    this.contentFailed = false
    let opened = false
    await this.pageTasks.run(async () => {
      opened = await openSavedContent(model, this.state.platform,
        (model: MessageModel): void => {
          this.stack.pushPathByName(RouteNames.MEDIA_PREVIEW,
            new ChatRouteParams(model.message.conversationId, model.message.messageClientId))
        }, (model: MessageModel): void => {
          this.stack.pushPathByName(RouteNames.MERGE_DETAIL,
            new ChatRouteParams(model.message.conversationId, model.message.messageClientId))
        })
    }, () => { if (!opened) { this.contentError() } }, () => this.contentError())
  }
  private openLink(url: string): void {
    this.contentFailed = false
    this.pageTasks.run(() => this.state.openLink(url), () => {}, () => this.contentError())
  }
  private contentError(): void {
    this.contentFailed = true
    this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_action_failed') })
  }
  build() {
    NavDestination() {
      RelativeContainer() {
        if (this.state.saved.length === 0) {
          Column() {
            OsEmpty({ title: this.state.savedFailed ? $r('app.string.os_load_failed') : $r('app.string.os_msg_no_saved'),
              loading: this.state.savedLoading, retry: this.state.savedFailed, onRetry: () => { this.state.loadCollections() } })
          }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ top: 68 }).justifyContent(FlexAlign.Center)
        } else {
          List({ space: 14 }) {
            if (this.contentFailed || this.state.savedFailed) {
              ListItem() {
                Text($r('app.string.os_msg_action_failed')).fontSize(12).fontColor($r('app.color.os_danger'))
                  .width('100%').textAlign(TextAlign.Center)
              }
            }
            ForEach(this.state.saved, (item: SavedMessage) => {
              ListItem() {
                Column({ space: 14 }) {
                  Row({ space: 10 }) {
                    OsIcon({ source: $r('app.media.os_favorite'), iconSize: 20, tint: $r('app.color.os_text_primary') })
                    Column({ space: 3 }) {
                      Text(savedSenderName(item) || $r('app.string.os_msg_saved_message')).fontSize(14).fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.os_text_primary')).maxLines(1).width('100%')
                        .direction(this.ui.direction).textAlign(TextAlign.Start).textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(messageDate(item.collection.createTime, this.ui.language)).fontSize(12).fontColor($r('app.color.os_text_tertiary'))
                        .direction(this.ui.language === 'ar' ? Direction.Rtl : Direction.Ltr)
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                    Button({ type: ButtonType.Circle }) {
                      OsIcon({ source: $r('app.media.os_delete'), iconSize: 18, tint: $r('app.color.os_text_secondary') })
                    }.width(32).height(32).backgroundColor($r('app.color.os_background')).enabled(this.state.sdkReady)
                      .accessibilityText($r('app.string.os_delete')).onClick(() => this.remove(item))
                  }.direction(this.ui.direction).width('100%')
                  Column() {
                    if (item.message) {
                      MessageBody({ model: item.message, compact: true, bubbleStyle: false, maxWidth: 310,
                        onOpen: () => { this.openContent(item) }, onLink: (url: string) => {
                          this.openLink(url)
                        } })
                    } else {
                      Text($r('app.string.os_msg_saved_unavailable')).fontSize(14).fontColor($r('app.color.os_text_tertiary'))
                    }
                  }.width('100%').alignItems(HorizontalAlign.Start)
                  Button($r('app.string.os_msg_locate')).fontSize(12).height(34).fontColor($r('app.color.os_link'))
                    .backgroundColor($r('app.color.os_background')).borderRadius(18).alignSelf(ItemAlign.End)
                    .enabled(item.message !== undefined).onClick(() => this.open(item))
                }.width('100%').padding(16).borderRadius(24).backgroundColor($r('app.color.os_surface'))
              }
            }, (item: SavedMessage): string => item.collection.collectionId)
          }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ left: 14, right: 14 }).contentStartOffset(82).contentEndOffset(24).scrollBar(BarState.Off)
        }
        Column() { MessagePageHeader({ title: $r('app.string.os_msg_saved_items'), onBack: () => this.stack.pop() }) }.id('message-page-navigation').width('100%').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
    }).onShown(() => { this.pageTasks.show(); this.state.loadCollections() })
      .onHidden(() => { this.pageTasks.hide(); this.state.platform.stopAudio?.().catch(() => {}) })
      .onDisAppear(() => this.pageTasks.hide())
  }
}
