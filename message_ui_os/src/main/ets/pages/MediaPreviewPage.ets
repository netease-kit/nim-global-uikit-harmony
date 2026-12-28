import { LengthMetrics } from '@kit.ArkUI'
import { MediaPreviewVideo } from '../view/MediaPreviewVideo'
import { MessagePageHeader } from '../view/MessagePageHeader'
import { OsGlassButton, OsEmpty, OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageState } from '../state/MessageState'
import { ChatSession } from '../state/ChatSession'
import { MessageModel } from '../model/MessageModel'
import { MediaPreviewRouteParams } from '../view/MediaPreviewRoute'
import { previewMedia } from '../view/PreviewMedia'
import { selectedMediaIndex } from '../logic/MessageBehavior'
import { MessageMediaRequest } from '../view/MessagePresentation'
import { localMediaDisplayUri } from '../view/MediaDisplaySource'
import { resolveSavedContent } from '../view/SavedContent'
import { MessagePageTasks } from '../view/MessagePageTasks'
import { videoPreviewPoster } from '../view/VideoPoster'

@ComponentV2
struct MediaPreviewItem {
  @Param @Require model: MessageModel
  @Local zoom: number = 1
  @Param active: boolean = true
  @Local previewUri: string = ''
  @Local posterUri: string = ''
  @Local resolving: boolean = false
  private mediaRequest: MessageMediaRequest = new MessageMediaRequest()
  private posterRequest: MessageMediaRequest = new MessageMediaRequest()
  private initialZoom: number = 1
  aboutToAppear(): void { this.resolvePreview() }
  aboutToDisappear(): void { this.mediaRequest.cancel(); this.posterRequest.cancel() }
  @Monitor('model', 'model.localMediaUri')
  private resolvePreview(): void {
    const model = this.model
    if (model.message.messageType === 3) {
      this.posterRequest.begin([], async (): Promise<string> => videoPreviewPoster(model,
        this.getUIContext().getHostContext()?.cacheDir ?? ''), (uri: string): void => { this.posterUri = uri })
    } else { this.posterRequest.cancel(); this.posterUri = '' }
    this.mediaRequest.begin([localMediaDisplayUri(model.localMediaUri), localMediaDisplayUri(model.file?.path ?? ''),
      model.file?.url ?? ''], async (): Promise<string> => {
      const source = await MessageState.shared.platform.ensureLocalMedia?.(model) ?? ''
      return localMediaDisplayUri(source)
    }, (uri: string): void => { this.previewUri = uri }, (loading: boolean): void => { this.resolving = loading })
  }

  @Builder
  private video(uri: string) {
    MediaPreviewVideo({ model: this.model, uri: uri, previewUri: this.posterUri, active: this.active,
      onFailure: () => this.mediaRequest.failed(uri) })
  }
  @Builder
  private image(uri: string) {
    Image(uri).width('100%').height('100%').objectFit(ImageFit.Contain).draggable(false)
      .scale({ x: this.zoom, y: this.zoom })
      .onError(() => { this.mediaRequest.failed(uri) })
      .gesture(PinchGesture().onActionStart(() => { this.initialZoom = this.zoom })
        .onActionUpdate((event: GestureEvent) => { this.zoom = Math.max(1, Math.min(4, this.initialZoom * event.scale)) }))
  }
  build() {
    Stack() {
      if (this.model.message.messageType === 3 && this.previewUri.length > 0) {
        this.video(this.previewUri)
      } else if (this.previewUri.length > 0) {
        this.image(this.previewUri)
      } else {
        OsEmpty({ title: $r('app.string.os_msg_media_unavailable'), loading: this.resolving,
          retry: !this.resolving && MessageState.shared.platform.ensureLocalMedia !== undefined,
          onRetry: () => this.resolvePreview() })
      }
    }.width('100%').height('100%').padding({ top: 60 }).clip(true)
  }
}

@Builder
export function MediaPreviewPageBuilder() { MediaPreviewPage() }
@ComponentV2
export struct MediaPreviewPage {
  @Local session: ChatSession = new ChatSession('')
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local items: MessageModel[] = []
  @Local currentIndex: number = 0
  @Local saving: boolean = false
  @Local sharing: boolean = false
  @Local pageVisible: boolean = false
  private sourceMessageClientId: string = ''
  private stack: NavPathStack = new NavPathStack()
  private pageTasks: MessagePageTasks = new MessagePageTasks()
  private async save(): Promise<void> {
    const model = this.items[this.currentIndex]
    if (!model || this.saving) { return }
    this.saving = true
    let result = false
    await this.pageTasks.run(async () => { result = await this.state.saveMedia(model) }, () => {
      this.saving = false
      this.getUIContext().getPromptAction().showToast({ message: result ?
        $r('app.string.os_msg_saved_album') : $r('app.string.os_msg_save_album_failed') })
    }, () => {
      this.saving = false
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_save_album_failed') })
    })
  }
  private async share(): Promise<void> {
    const model = this.items[this.currentIndex]
    if (!model || this.sharing) { return }
    this.sharing = true
    await this.pageTasks.run(async () => {
      if (!this.state.platform.shareFile) { throw new Error('Sharing unavailable') }
      await this.state.platform.shareFile(model)
    }, () => { this.sharing = false }, () => {
      this.sharing = false
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_save_album_failed') })
    })
  }
  @Builder private navigation() {
    Row({ space: 12 }) {
      OsGlassButton({ source: $r('app.media.os_close'), label: $r('app.string.os_cancel'), buttonSize: 44,
        onPress: () => this.stack.pop() })
      Blank().layoutWeight(1)
      if (this.items.length > 0) {
        OsGlassButton({ source: $r('app.media.os_share'), label: $r('app.string.os_msg_share'), buttonSize: 44,
          onPress: () => { if (!this.sharing) { this.share() } } })
        OsGlassButton({ source: $r('app.media.os_download'), label: $r('app.string.os_msg_save_album'), buttonSize: 44,
          onPress: () => { if (!this.saving) { this.save() } } })
      }
    }.direction(this.ui.direction).width('100%').height(60).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
  }
  build() {
    NavDestination() {
      RelativeContainer() {
        if (this.items.length > 0) {
          Swiper() {
            ForEach(this.items, (model: MessageModel, index: number) => { MediaPreviewItem({ model: model, active: this.pageVisible && index === this.currentIndex }) },
              (model: MessageModel): string => model.message.messageClientId)
          }.id('media-preview-content').width('100%').height('100%').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).index(this.currentIndex).loop(false).indicator(false)
            .onChange((index: number) => { this.currentIndex = index })
          Column() { this.navigation() }.id('message-page-navigation').width('100%')
            .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
          if (this.items.length > 1) {
            Text(`${this.currentIndex + 1} / ${this.items.length}`).fontSize(12).direction(Direction.Ltr)
              .id('media-preview-page-count').fontColor($r('app.color.os_text_secondary'))
              .margin({ bottom: 12 }).alignRules({ middle: { anchor: '__container__', align: HorizontalAlign.Center },
                bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
          }
        } else {
          Column() { OsEmpty({ title: $r('app.string.os_msg_media_unavailable') }) }
            .width('100%').height('100%').id('media-preview-empty').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).justifyContent(FlexAlign.Center)
          Column() { MessagePageHeader({ title: $r('app.string.os_msg_shared_media'), onBack: () => this.stack.pop() }) }.id('message-page-navigation').width('100%').alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        }
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      const params = context.pathInfo.param as MediaPreviewRouteParams
      this.session = this.state.session(params?.conversationId ?? '')
      this.sourceMessageClientId = params?.sourceMessageClientId ?? ''
      const galleryParentId = params?.galleryParentMessageClientId || this.sourceMessageClientId
      const embedded = galleryParentId ? resolveSavedContent(this.session, this.state.saved, galleryParentId)?.mergeMessages ?? [] : undefined
      this.items = previewMedia(this.session.messages, this.session.media, params?.messageClientId ?? '', embedded)
      const selected = galleryParentId ? this.items.find((model: MessageModel): boolean => model.message.messageClientId === params?.messageClientId) :
        resolveSavedContent(this.session, this.state.saved, params?.messageClientId ?? '')
      if (!galleryParentId && selected && (selected.message.messageType === 1 || selected.message.messageType === 3) &&
        !this.items.some((model: MessageModel): boolean => model.message.messageClientId === selected.message.messageClientId)) {
        this.items = [selected]
      }
      const index = selectedMediaIndex(this.items.map((model: MessageModel): string => model.message.messageClientId), params?.messageClientId ?? '')
      if (index < 0) { this.items = []; this.currentIndex = 0 } else { this.currentIndex = index }
    }).onShown(() => { this.pageVisible = true; this.pageTasks.show(); this.saving = false })
      .onHidden(() => { this.pageVisible = false; this.pageTasks.hide() }).onDisAppear(() => { this.pageVisible = false; this.pageTasks.hide() })
  }
}
