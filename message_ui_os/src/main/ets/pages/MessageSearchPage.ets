import { LengthMetrics } from '@kit.ArkUI'
import { ChatRouteParams, OsGlassButton, OsIcon, OsAvatar, OsSearchField, OsSearchName, OsUiState, RouteNames, formatMonthName } from '@nimkit-overseas/chat_core_os'
import { MessageState } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'
import { MessageModel } from '../model/MessageModel'
import { navigateToMessage } from '../navigation/MessageNavigation'
import { messageDate } from '../logic/MessageText'
import { fileMessageIcon } from '../logic/FileTypeIcon'
import { ChatGlass } from '../view/ChatGlass'
import { MessageMedia } from '../view/MessageMedia'

@ComponentV2
struct SearchEmptyState {
  @Param title: ResourceStr = ''
  @Param loading: boolean = false
  @Param retry: boolean = false
  @Event onRetry: () => void = () => {}
  build() {
    Column({ space: 12 }) {
      if (this.loading) {
        LoadingProgress().width(32).height(32).color($r('app.color.os_text_secondary'))
      } else {
        Image($r('app.media.os_search_empty')).width(72).height(78).objectFit(ImageFit.Contain)
        Text(this.title).fontSize(14).fontColor($r('app.color.os_text_tertiary')).textAlign(TextAlign.Center)
        if (this.retry) {
          Button($r('app.string.os_retry')).fontSize(14).height(36).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
            .fontColor($r('app.color.os_on_control')).backgroundColor($r('app.color.os_control')).onClick(() => this.onRetry())
        }
      }
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
  }
}

@Builder
export function MessageSearchPageBuilder() { MessageSearchPage() }
@ComponentV2
export struct MessageSearchPage {
  @Local session: ChatSession = new ChatSession('')
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local headerHeight: number = 100
  @Local sceneWidth: number = 402
  @Local category: number = 0
  private stack: NavPathStack = new NavPathStack()

  private search(value: string): void {
    this.session.searchText = value
    this.session.searchFailed = false
    if (!value.trim()) { this.state.searchText(this.session, ''); return }
    // 每次输入立即发起搜索，进入加载中状态；返回后再展示结果或无结果。
    this.session.searchResults = []
    this.session.searchHasMore = false
    this.state.searchText(this.session)
    if (this.category === 1) { this.ensureFileMatches().catch(() => {}) }
  }
  private selectCategory(index: number): void {
    if (this.category === index) { return }
    this.category = index
    if (index === 0 && this.session.searchText.trim() && this.session.searchResults.length === 0) {
      this.state.searchText(this.session)
    }
    if (index === 1 && this.session.searchText.trim()) { this.ensureFileMatches().catch(() => {}) }
  }
  private fileName(model: MessageModel): string {
    return model.file?.name ?? model.file?.path?.substring(model.file.path.lastIndexOf('/') + 1) ?? ''
  }
  private fileMatches(model: MessageModel, query: string): boolean {
    const needle = query.trim().toLocaleLowerCase()
    return !needle || this.fileName(model).toLocaleLowerCase().includes(needle)
  }
  private matchingFiles(session: ChatSession, query: string): MessageModel[] {
    return session.files.filter((model: MessageModel): boolean =>
      model.message.messageType === 6 && this.fileMatches(model, query))
  }
  private files(): MessageModel[] {
    return this.matchingFiles(this.session, this.session.searchText)
  }
  /** 文件搜索不使用 FTS 关键字；先取文件消息，再在已加载列表内按文件名过滤。 */
  private async ensureFileMatches(): Promise<void> {
    const session = this.session
    const query = session.searchText.trim()
    if (!query) { return }
    while (this.session === session && session.searchText.trim() === query && session.filesHasMore &&
      !session.filesLoadingMore && this.matchingFiles(session, query).length === 0) {
      const before = session.files.length
      await this.state.loadMoreLocalFiles(session)
      if (session.files.length === before) { break }
    }
  }
  private mediaItems(): MessageModel[] {
    return this.session.media.filter((model: MessageModel): boolean =>
      model.message.messageType === 1 || model.message.messageType === 3)
      .sort((first: MessageModel, second: MessageModel): number => second.message.createTime - first.message.createTime)
  }
  private month(timestamp: number): string {
    const date = new Date(timestamp)
    return `${date.getFullYear()} / ${(date.getMonth() + 1).toString().padStart(2, '0')}`
  }
  private months(): string[] {
    const result: string[] = []
    this.mediaItems().forEach((model: MessageModel): void => {
      const key = this.month(model.message.createTime)
      if (!result.includes(key)) { result.push(key) }
    })
    return result
  }
  private monthMedia(month: string): MessageModel[] {
    return this.mediaItems().filter((model: MessageModel): boolean => this.month(model.message.createTime) === month)
  }
  private monthLabel(timestamp: number): string {
    return formatMonthName(timestamp, this.ui.language)
  }
  private tileSize(): number { return Math.max(60, (this.sceneWidth - 24 - 6) / 4) }
  private openFileItem(model: MessageModel): void {
    this.state.openFile(model).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_action_failed') })
    })
  }
  private snippetValue(value: string): string {
    const query = this.session.searchText.trim()
    const keyword = query.toLocaleLowerCase()
    if (!keyword) { return '' }
    const match = value.toLocaleLowerCase().indexOf(keyword)
    if (match < 0) { return value.length > 54 ? `${value.slice(0, 54)}...` : value }
    const start = Math.max(0, match - 12)
    const end = Math.min(value.length, Math.max(start + 54, match + query.length))
    return `${start > 0 ? '...' : ''}${value.slice(start, end)}${end < value.length ? '...' : ''}`
  }
  @Monitor('session.localSearchLoading')
  private fileLoadingChanged(): void {
    if (this.category === 1 && this.session.searchText.trim() && !this.session.localSearchLoading) {
      this.ensureFileMatches().catch(() => {})
    }
  }
  @Builder private snippet(value: string) {
    Text() {
      if (this.session.searchText.trim() && value.toLocaleLowerCase().includes(this.session.searchText.trim().toLocaleLowerCase())) {
        Span(value.slice(0, value.toLocaleLowerCase().indexOf(this.session.searchText.trim().toLocaleLowerCase())))
        Span(value.slice(value.toLocaleLowerCase().indexOf(this.session.searchText.trim().toLocaleLowerCase()),
          value.toLocaleLowerCase().indexOf(this.session.searchText.trim().toLocaleLowerCase()) + this.session.searchText.trim().length))
          .fontColor($r('app.color.os_link')).fontWeight(FontWeight.Medium)
        Span(value.slice(value.toLocaleLowerCase().indexOf(this.session.searchText.trim().toLocaleLowerCase()) + this.session.searchText.trim().length))
      } else { Span(value) }
    }.fontSize(14).fontColor($r('app.color.os_text_primary')).direction(this.ui.direction).textAlign(TextAlign.Start)
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
  }
  @Builder private tabItem(label: Resource, index: number) {
    Text(label).fontSize(13).maxLines(1).textAlign(TextAlign.Center)
      .fontWeight(index === this.category ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(index === this.category ? $r('app.color.os_text_primary') : $r('app.color.os_text_secondary'))
      .padding({ top: LengthMetrics.vp(8), bottom: LengthMetrics.vp(8) })
      .border({ width: { bottom: 2 }, color: index === this.category ? $r('app.color.os_text_primary') : Color.Transparent })
      .onClick(() => this.selectCategory(index))
  }
  @Builder private tabs() {
    Row({ space: 24 }) {
      this.tabItem($r('app.string.os_msg_search_tab_messages'), 0)
      this.tabItem($r('app.string.os_msg_search_tab_files'), 1)
      this.tabItem($r('app.string.os_msg_search_tab_media'), 2)
    }.direction(this.ui.direction).width('100%').height(40).justifyContent(FlexAlign.Start).alignItems(VerticalAlign.Bottom)
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
      .padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
  }
  @Builder private locateMenu(model: MessageModel) {
    Menu() {
      MenuItem({ startIcon: $r('app.media.os_chat'), content: $r('app.string.os_msg_locate') })
        .onClick(() => navigateToMessage(this.stack, this.session, model.message.messageClientId))
    }.direction(this.ui.direction)
  }
  @Builder private header() {
    Column() {
      Row({ space: 12 }) {
        OsGlassButton({ source: $r('app.media.os_chat_back'),
          label: $r('app.string.os_back'), buttonSize: 44, onPress: () => this.stack.pop() })
        OsSearchField({ value: this.session.searchText, inputId: 'message-search-input', placeholder: $r('app.string.os_search'),
          placeholderTint: $r('app.color.os_text_tertiary'), onChange: (value: string) => this.search(value) }).layoutWeight(1)
      }.direction(this.ui.direction).width('100%').height(60).padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
      this.tabs()
    }.id('message-page-navigation').width('100%').onAreaChange((_old: Area, area: Area) => {
      const height = Number(area.height)
      if (height > 0 && height !== this.headerHeight) { this.headerHeight = height }
    })
  }
  @Builder private loadingMore() {
    if (this.session.searchLoadingMore) {
      ListItem() {
        Row() { LoadingProgress().width(24).height(24).color($r('app.color.os_text_secondary')) }
          .width('100%').height(48).justifyContent(FlexAlign.Center)
      }
    }
  }
  @Builder private filesLoadingMore() {
    if (this.session.filesLoadingMore) {
      ListItem() {
        Row() { LoadingProgress().width(24).height(24).color($r('app.color.os_text_secondary')) }
          .width('100%').height(48).justifyContent(FlexAlign.Center)
      }
    }
  }
  @Builder private mediaLoadingMore() {
    if (this.session.mediaLoadingMore) {
      ListItem() {
        Row() { LoadingProgress().width(24).height(24).color($r('app.color.os_text_secondary')) }
          .width('100%').height(48).justifyContent(FlexAlign.Center)
      }
    }
  }
  @Builder private messageResultRow(model: MessageModel) {
    Row({ space: 12 }) {
      OsAvatar({ accountId: model.message.senderId, name: model.senderAvatarName,
        avatar: model.senderAvatar, avatarSize: 36 })
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(model.senderName).direction(this.ui.direction).textAlign(TextAlign.Start).fontSize(14)
            .fontColor($r('app.color.os_text_tertiary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          Text(messageDate(model.message.createTime, this.ui.language)).fontSize(12).fontColor($r('app.color.os_text_tertiary'))
            .direction(this.ui.language === 'ar' ? Direction.Rtl : Direction.Ltr)
            .maxLines(1).constraintSize({ maxWidth: 88 }).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.direction(this.ui.direction).width('100%')
        this.snippet(this.snippetValue(model.message.text ?? ''))
      }.direction(this.ui.direction).layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.direction(this.ui.direction).width('100%').height(64).padding({ start: LengthMetrics.vp(14), end: LengthMetrics.vp(14) })
      .onClick(() => navigateToMessage(this.stack, this.session, model.message.messageClientId))
  }
  @Builder private messagesContent() {
    if (this.session.searchResults.length > 0) {
      List() {
        ForEach(this.session.searchResults, (model: MessageModel) => {
          ListItem() { this.messageResultRow(model) }
        }, (model: MessageModel): string => model.message.messageClientId)
        this.loadingMore()
      }.width('100%').layoutWeight(1).contentEndOffset(20).scrollBar(BarState.Off)
        .onReachEnd(() => {
          if (this.session.searchHasMore && !this.session.searchLoadingMore) { this.state.loadMoreSearchText(this.session) }
        })
    } else {
      SearchEmptyState({ title: this.session.searchFailed ? $r('app.string.os_load_failed') :
        (this.session.searchText.trim() ? $r('app.string.os_msg_no_results') : $r('app.string.os_msg_search_empty')),
        loading: this.session.searchLoading, retry: this.session.searchFailed,
        onRetry: () => { this.state.searchText(this.session) } }).layoutWeight(1)
    }
  }
  @Builder private fileTypeIcon(model: MessageModel) {
    Image(fileMessageIcon(this.fileName(model), model.file?.ext))
      .width(36).height(36).objectFit(ImageFit.Contain).draggable(false)
  }
  @Builder private fileRow(model: MessageModel) {
    Row({ space: 12 }) {
      this.fileTypeIcon(model)
      Column({ space: 3 }) {
        OsSearchName({ name: this.fileName(model), query: this.session.searchText, fontSize: 14, lineHeight: 20 })
        Text(`${model.senderName} · ${messageDate(model.message.createTime, this.ui.language)}`).fontSize(12)
          .fontColor($r('app.color.os_text_tertiary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: $r('app.media.os_more'), iconSize: 18, tint: $r('app.color.os_text_secondary') })
      }.width(32).height(32).padding(0).backgroundColor(Color.Transparent).accessibilityText($r('app.string.os_msg_locate'))
        .onClick(() => navigateToMessage(this.stack, this.session, model.message.messageClientId))
    }.direction(this.ui.direction).width('100%').height(64)
      .padding({ start: LengthMetrics.vp(14), end: LengthMetrics.vp(14) })
      .bindContextMenu(this.locateMenu(model), ResponseType.LongPress)
      .onClick(() => this.openFileItem(model))
  }
  @Builder private filesContent() {
    if (this.files().length > 0) {
      List({ space: 0 }) {
        ForEach(this.files(), (model: MessageModel) => {
          ListItem() { this.fileRow(model) }
        }, (model: MessageModel): string => model.message.messageClientId)
        this.filesLoadingMore()
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
        .onReachEnd(() => {
          if (this.session.filesHasMore && !this.session.filesLoadingMore) { this.state.loadMoreLocalFiles(this.session) }
        })
    } else {
      SearchEmptyState({ title: this.session.localSearchFailed ? $r('app.string.os_load_failed') :
        (this.session.searchText.trim() ? $r('app.string.os_no_results') : $r('app.string.os_msg_no_files')),
        loading: this.session.localSearchLoading, retry: this.session.localSearchFailed,
        onRetry: () => { this.state.searchLocalFiles(this.session) } }).layoutWeight(1)
    }
  }
  @Builder private mediaContent() {
    if (this.mediaItems().length > 0) {
      List({ space: 22 }) {
        ForEach(this.months(), (month: string) => {
          ListItem() {
            Column({ space: 10 }) {
              Text(this.monthLabel(this.monthMedia(month)[0]?.message.createTime ?? 0)).fontSize(14).fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.os_text_primary')).direction(this.ui.direction).textAlign(TextAlign.Start)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Grid() {
                ForEach(this.monthMedia(month), (model: MessageModel) => {
                  GridItem() {
                    Stack({ alignContent: Alignment.BottomEnd }) {
                      MessageMedia({ model: model, mediaWidth: this.tileSize(), mediaHeight: this.tileSize(), cornerRadius: 2,
                        onOpen: (item: MessageModel) => this.stack.pushPathByName(RouteNames.MEDIA_PREVIEW,
                          new ChatRouteParams(this.session.conversationId, item.message.messageClientId)) })
                    }.width('100%').height(this.tileSize()).borderRadius(2).clip(true)
                      .bindContextMenu(this.locateMenu(model), ResponseType.LongPress)
                  }.height(this.tileSize())
                }, (model: MessageModel): string => model.message.messageClientId)
              }.width('100%').columnsTemplate('1fr 1fr 1fr 1fr').columnsGap(2).rowsGap(2)
                .height(Math.ceil(this.monthMedia(month).length / 4) * (this.tileSize() + 2) - 2).scrollBar(BarState.Off)
            }.width('100%')
          }
        }, (month: string): string => month)
        this.mediaLoadingMore()
      }.width('100%').layoutWeight(1).padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(12) })
        .contentEndOffset(24).scrollBar(BarState.Off)
        .onReachEnd(() => {
          if (this.session.mediaHasMore && !this.session.mediaLoadingMore) { this.state.loadMoreLocalMedia(this.session) }
        })
    } else {
      SearchEmptyState({ title: this.session.localSearchFailed ? $r('app.string.os_load_failed') : $r('app.string.os_msg_no_media'),
        loading: this.session.localSearchLoading, retry: this.session.localSearchFailed,
        onRetry: () => { this.state.searchLocalMedia(this.session) } }).layoutWeight(1)
    }
  }
  @Builder private content() {
    Column() {
      if (this.category === 0) { this.messagesContent() }
      else if (this.category === 1) { this.filesContent() }
      else { this.mediaContent() }
    }.id('message-page-body').width('100%').height('100%').padding({ top: this.headerHeight })
      .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End },
        top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
  }
  build() {
    NavDestination() {
      RelativeContainer() {
        this.content()
        ChatGlass().width('100%').height(this.headerHeight)
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        this.header()
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
        .onAreaChange((_old: Area, area: Area) => {
          const width = Number(area.width)
          if (width > 0 && width !== this.sceneWidth) { this.sceneWidth = width }
        })
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      const params = context.pathInfo.param as ChatRouteParams
      this.session = this.state.session(params?.conversationId ?? '')
      this.state.searchLocalMedia(this.session)
      this.state.searchLocalFiles(this.session)
    })
  }
}
