import { messageSceneTitle } from '../view/MessagePresentation'
import { MessagePageHeader } from '../view/MessagePageHeader'
import { MessageMedia } from '../view/MessageMedia'
import { OsIcon, OsEmpty, OsUiState, RouteNames, ChatRouteParams, formatCalendarMonth } from '@nimkit-overseas/chat_core_os'
import { MessageState } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'
import { MessageModel } from '../model/MessageModel'
import { navigateToMessage } from '../navigation/MessageNavigation'
import { LocateMessageSheet } from '../view/LocateMessageSheet'

@Builder
export function SharedMediaPageBuilder() { SharedMediaPage() }
@ComponentV2
export struct SharedMediaPage {
  @Local sceneWidth: number = 402
  private tileSize(): number { return Math.max(60, (this.sceneWidth - 36) / 3) }

  @Local session: ChatSession = new ChatSession('')
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local locateTarget?: MessageModel
  private stack: NavPathStack = new NavPathStack()
  private media(): MessageModel[] {
    return this.session.media.filter((item: MessageModel): boolean =>
      item.message.messageType === 1 || item.message.messageType === 3)
      .sort((a: MessageModel, b: MessageModel): number => b.message.createTime - a.message.createTime)
  }
  private month(timestamp: number): string {
    const date = new Date(timestamp)
    return `${date.getFullYear()} / ${(date.getMonth() + 1).toString().padStart(2, '0')}`
  }
  private months(): string[] {
    const result: string[] = []
    this.media().forEach((item: MessageModel): void => {
      const key = this.month(item.message.createTime)
      if (!result.includes(key)) { result.push(key) }
    })
    return result
  }
  private monthMedia(month: string): MessageModel[] {
    return this.media().filter((model: MessageModel): boolean => this.month(model.message.createTime) === month)
  }
  private locate(): void {
    const id = this.locateTarget?.message.messageClientId ?? ''
    this.locateTarget = undefined
    navigateToMessage(this.stack, this.session, id)
  }
  build() {
    NavDestination() {
      RelativeContainer() {
        if (this.media().length === 0) {
          Column() {
            OsEmpty({ title: this.session.localSearchFailed ? $r('app.string.os_load_failed') : $r('app.string.os_msg_no_media'),
              loading: this.session.localSearchLoading, retry: this.session.localSearchFailed,
              onRetry: () => { this.state.searchLocalMedia(this.session) } })
          }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ top: 68 }).justifyContent(FlexAlign.Center)
        } else {
          List({ space: 22 }) {
            ForEach(this.months(), (month: string) => {
              ListItem() {
                Column({ space: 12 }) {
                  Row() {
                    Text(formatCalendarMonth(this.monthMedia(month)[0]?.message.createTime ?? 0, this.ui.language))
                      .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
                      .direction(this.ui.language === 'ar' ? Direction.Rtl : Direction.Ltr)
                      .maxLines(1).constraintSize({ maxWidth: '80%' }).textOverflow({ overflow: TextOverflow.Ellipsis })
                    Blank()
                    Text(this.monthMedia(month).length.toString()).fontSize(12).fontColor($r('app.color.os_text_tertiary'))
                  }.direction(this.ui.direction).width('100%')
                  Grid() {
                    ForEach(this.monthMedia(month), (model: MessageModel) => {
                      GridItem() {
                        Stack({ alignContent: Alignment.BottomEnd }) {
                          MessageMedia({ model, mediaWidth: this.tileSize(), mediaHeight: this.tileSize(), cornerRadius: 18,
                            onOpen: () => this.stack.pushPathByName(RouteNames.MEDIA_PREVIEW,
                              new ChatRouteParams(this.session.conversationId, model.message.messageClientId)) })
                        }.width('100%').height(this.tileSize()).borderRadius(18).clip(true).backgroundColor($r('app.color.os_surface'))
                          .gesture(LongPressGesture({ duration: 500 }).onAction(() => { this.locateTarget = model }))
                      }.height(this.tileSize())
                    }, (model: MessageModel): string => model.message.messageClientId)
                  }.width('100%').columnsTemplate('1fr 1fr 1fr').columnsGap(4).rowsGap(4)
                    .height(Math.ceil(this.monthMedia(month).length / 3) * (this.tileSize() + 4) - 4).scrollBar(BarState.Off)
                }.width('100%')
              }
            }, (month: string): string => month)
          }.width('100%').height('100%').id('message-page-body').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ left: 14, right: 14 }).contentStartOffset(82).contentEndOffset(24).scrollBar(BarState.Off)
            .onReachEnd(() => { if (this.session.mediaHasMore && !this.session.mediaLoadingMore) { this.state.loadMoreLocalMedia(this.session) } })
        }
        Column() { MessagePageHeader({ title: $r('app.string.os_msg_shared_media'), caption: messageSceneTitle(this.session.title, this.session.conversationId), onBack: () => this.stack.pop() }) }.id('message-page-navigation').width('100%').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        if (this.locateTarget) { LocateMessageSheet({ onLocate: () => this.locate(), onClose: () => { this.locateTarget = undefined } }) }
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
        .onAreaChange((_old: Area, area: Area) => { const width = Number(area.width); if (width > 0 && width !== this.sceneWidth) { this.sceneWidth = width } })
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      const params = context.pathInfo.param as ChatRouteParams
      this.session = this.state.session(params?.conversationId ?? '')
      this.state.searchLocalMedia(this.session)
    }).onBackPressed(() => { if (this.locateTarget) { this.locateTarget = undefined; return true }; return false })
  }
}
