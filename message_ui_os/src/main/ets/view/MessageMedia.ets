import { LengthMetrics } from '@kit.ArkUI'
import { ChatCore, OsIcon } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { MessageMediaRequest, MessageThumbnailCache } from './MessagePresentation'
import { localMediaDisplayUri, videoFrameFallbackUrl } from './MediaDisplaySource'
import { videoPoster } from './VideoPoster'

/** 缩略图专用展示组件：预览原图仍由onOpen的既有业务处理。 */
@ComponentV2
export struct MessageMedia {
  @Param @Require model: MessageModel
  @Param mediaWidth: number = 200
  @Param mediaHeight: number = 150
  @Param cornerRadius: number = 20
  @Param videoOverlay: boolean = true
  @Param compactOverlay: boolean = false
  @Param quoted: boolean = false
  @Event onOpen: (model: MessageModel) => void = () => {}
  @Local displayUri: string = ''
  private cacheKey: string = ''
  private request: MessageMediaRequest = new MessageMediaRequest()

  aboutToAppear(): void { this.refresh() }
  aboutToDisappear(): void { this.request.cancel() }

  @Monitor('model', 'model.message', 'model.localMediaUri', 'mediaWidth', 'mediaHeight')
  refresh(): void {
    const model = this.model
    const video = model.message.messageType === 3
    const local: string[] = []
    if (!video) {
      const downloaded = localMediaDisplayUri(model.localMediaUri)
      const original = localMediaDisplayUri(model.file?.path ?? '')
      if (downloaded) { local.push(downloaded) }
      if (original) { local.push(original) }
    }
    const width = Math.max(1, Math.ceil(this.getUIContext().vp2px(this.mediaWidth)))
    const height = Math.max(1, Math.ceil(this.getUIContext().vp2px(this.mediaHeight)))
    const key = `${model.message.messageClientId}:${model.file?.url ?? ''}:${model.file?.path ?? ''}:${model.localMediaUri}:${width}:${height}`
    this.cacheKey = key
    const cached = MessageThumbnailCache.shared.get(key)
    if (cached) { local.unshift(cached) }
    this.request.begin(local, async (): Promise<string> => {
      if (video) {
        return videoPoster(model, this.getUIContext().getHostContext()?.cacheDir ?? '', width, height)
      }
      if (!model.message.attachment) { return '' }
      const result = await ChatCore.sdk.storageUtil?.getImageThumbUrl(model.message.attachment, { width, height })
      return result?.url ?? ''
    }, (uri: string): void => { this.displayUri = uri }, (): void => {},
      [video ? videoFrameFallbackUrl(model.file?.url ?? '') : model.file?.url ?? ''])
  }

  @Builder
  private image(uri: string) {
    Image(uri).id('media-image').width('100%').height('100%').objectFit(ImageFit.Cover).draggable(false)
      .borderRadius(this.cornerRadius).clip(true)
      .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
      .onComplete(() => { if (this.displayUri === uri) { MessageThumbnailCache.shared.put(this.cacheKey, uri) } })
      .onError(() => {
        if (this.displayUri === uri) { MessageThumbnailCache.shared.remove(this.cacheKey, uri); this.request.failed(uri) }
      })
  }

  build() {
    Button({ type: ButtonType.Normal }) {
      RelativeContainer() {
        Column() {
          OsIcon({ source: this.model.message.messageType === 3 ? $r('app.media.os_video') : $r('app.media.os_chat'),
            iconSize: Math.min(26, this.mediaHeight / 2), tint: $r('app.color.os_text_tertiary') })
        }.id('media-placeholder').width('100%').height('100%').justifyContent(FlexAlign.Center)
          .borderRadius(this.cornerRadius).clip(true)
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
        if (this.displayUri) { this.image(this.displayUri) }
        if (this.model.message.messageType === 3 && this.videoOverlay) {
          Stack() {
            OsIcon({ source: $r('app.media.os_video_play_solid'), iconSize: this.compactOverlay ? 16 : 24, tint: $r('app.color.os_on_avatar') })
          }.id('media-play').width(this.compactOverlay ? 16 : 40).height(this.compactOverlay ? 16 : 40).borderRadius(20)
            .backgroundColor(this.quoted ? Color.Transparent : $r('app.color.os_video_play_background'))
            .alignRules({ middle: { anchor: '__container__', align: HorizontalAlign.Center }, center: { anchor: '__container__', align: VerticalAlign.Center } })
          if (!this.compactOverlay) {
          Text(`${Math.floor(this.model.duration / 60)}:${(this.model.duration % 60).toString().padStart(2, '0')}`)
            .fontSize(14).height(24).textAlign(TextAlign.Center).fontColor($r('app.color.os_on_avatar')).backgroundColor($r('app.color.os_video_play_background'))
            .id('media-duration').borderRadius(10).padding({ left: 8, right: 8 })
            .margin({ end: LengthMetrics.vp(8), bottom: LengthMetrics.vp(8) })
            .alignRules({ end: { anchor: '__container__', align: HorizontalAlign.End }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
          }
        }
        if (this.model.message.sendingState === 1 && this.model.transferProgress > 0 && this.model.transferProgress < 100) {
          Progress({ value: this.model.transferProgress, type: ProgressType.Ring }).id('media-progress').width(32).height(32).color($r('app.color.os_link'))
            .alignRules({ middle: { anchor: '__container__', align: HorizontalAlign.Center }, center: { anchor: '__container__', align: VerticalAlign.Center } })
        }
        if (this.quoted) {
          Column() {}.id('media-quote-frame').width('100%').height('100%')
            .border({ width: 1, color: $r('app.color.os_quote_media_border'), radius: this.cornerRadius })
            .borderRadius(this.cornerRadius).hitTestBehavior(HitTestMode.None)
            .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, end: { anchor: '__container__', align: HorizontalAlign.End }, top: { anchor: '__container__', align: VerticalAlign.Top }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } })
        }
      }.width(this.mediaWidth).height(this.mediaHeight).borderRadius(this.cornerRadius).clip(true)
    }.width(this.mediaWidth).height(this.mediaHeight).padding(0).borderRadius(this.cornerRadius).clip(true)
      .backgroundColor($r('app.color.os_surface')).stateEffect(false)
      .accessibilityText(this.displayUri ? (this.model.message.messageType === 3 ? $r('app.string.os_msg_video') :
        $r('app.string.os_msg_photo')) : $r('app.string.os_retry'))
      .onClick(() => { if (this.displayUri) { this.onOpen(this.model) } else { this.refresh() } })
  }
}
