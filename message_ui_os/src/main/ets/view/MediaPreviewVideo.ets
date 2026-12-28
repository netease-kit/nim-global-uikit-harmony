import { LengthMetrics } from '@kit.ArkUI'
import { V2NIMMessageVideoAttachment } from '@nimsdk/base'
import { OsIcon } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { videoPreviewSize, VideoPreviewSize, videoPreviewClock } from './VideoPreviewPresentation'

interface VideoPreparedEvent { duration: number }
interface VideoTimeEvent { time: number }

/** 原生Video负责播放；按正式稿提供视频内部的白色播放/进度/剩余时间，不使用系统黑色控制条。 */
@ComponentV2
export struct MediaPreviewVideo {
  @Param @Require model: MessageModel
  @Param uri: string = ''
  @Param previewUri: string = ''
  @Param active: boolean = true
  @Event onFailure: () => void = () => {}
  @Local playing: boolean = false
  @Local ready: boolean = false
  @Local duration: number = 0
  @Local positionSeconds: number = 0
  @Local seeking: boolean = false
  @Local viewportWidth: number = 402
  @Local viewportHeight: number = 700
  private controller: VideoController = new VideoController()

  @Monitor('active')
  private visibilityChanged(): void {
    if (!this.active) { this.pause() }
    else if (this.ready && !this.playing) { this.play() }
  }
  private prepared(event: VideoPreparedEvent): void {
    this.duration = event.duration; this.ready = true; this.visibilityChanged()
  }
  private play(): void {
    if (this.positionSeconds >= this.duration && this.duration > 0) { this.positionSeconds = 0; this.controller.setCurrentTime(0, SeekMode.Accurate) }
    this.controller.start()
  }
  private pause(): void { try { this.controller.pause() } catch (_) {}; this.playing = false }
  aboutToDisappear(): void { this.pause() }
  private started(): void { if (!this.active) { this.pause() } else { this.playing = true } }
  private toggle(): void {
    if (!this.active || !this.ready) { return }
    if (this.playing) { this.pause() }
    else { this.play() }
  }
  private frameSize(): VideoPreviewSize {
    const attachment = this.model.message.attachment as V2NIMMessageVideoAttachment | undefined
    return videoPreviewSize(attachment?.width ?? 0, attachment?.height ?? 0, this.viewportWidth, this.viewportHeight)
  }
  private seek(value: number, mode: SliderChangeMode): void {
    this.positionSeconds = Math.max(0, Math.min(this.duration, value))
    this.seeking = mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving
    if (!this.seeking && this.ready && this.active) { this.controller.setCurrentTime(this.positionSeconds, SeekMode.Accurate) }
  }
  @Builder
  private controls() {
    Row({ space: 8 }) {
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: this.playing ? $r('app.media.os_pause') : $r('app.media.os_video_play_solid'),
          iconSize: 32, tint: $r('app.color.os_on_avatar') })
      }.id('video-preview-play-toggle').width(40).height(40).padding(0).backgroundColor(Color.Transparent)
        .enabled(this.ready && this.active).accessibilityChecked(this.playing)
        .accessibilityText(this.playing ? $r('app.string.os_video_pause') : $r('app.string.os_video_play')).onClick(() => this.toggle())
      Slider({ value: this.positionSeconds, min: 0, max: Math.max(1, this.duration), step: 0.01, style: SliderStyle.OutSet })
        .id('video-preview-seek').layoutWeight(1).height(40).trackThickness(6).blockSize({ width: 16, height: 16 })
        .selectedColor($r('app.color.os_on_avatar')).blockColor($r('app.color.os_on_avatar'))
        .trackColor($r('app.color.os_video_seek_track')).enabled(this.ready && this.active)
        .onChange((value: number, mode: SliderChangeMode) => this.seek(value, mode))
      Text(videoPreviewClock(this.duration - this.positionSeconds)).id('video-preview-time').fontSize(14).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.os_on_avatar')).direction(Direction.Ltr).maxLines(1).width(42).textAlign(TextAlign.End)
    }.direction(Direction.Ltr).width('100%').height(40).padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) }).margin({ bottom: 20 })
  }
  build() {
    Stack() {
      Stack({ alignContent: Alignment.Bottom }) {
        Video({ src: this.uri, previewUri: this.previewUri, controller: this.controller })
          .width('100%').height('100%').autoPlay(false).controls(false).objectFit(ImageFit.Contain)
          .onPrepared((event: VideoPreparedEvent) => this.prepared(event))
          .onStart(() => this.started())
          .onPause(() => { this.playing = false })
          .onFinish(() => { this.playing = false; this.positionSeconds = this.duration })
          .onUpdate((event: VideoTimeEvent) => { if (!this.seeking) { this.positionSeconds = event.time } })
          .onError(() => { this.ready = false; this.playing = false; this.onFailure() })
          .onClick(() => this.toggle())
        this.controls()
      }.id('video-preview-frame').width(this.frameSize().width).height(this.frameSize().height).clip(true)
    }.width('100%').height('100%')
      .onAreaChange((_old: Area, area: Area) => {
        const width = Number(area.width), height = Number(area.height)
        if (width > 0 && width !== this.viewportWidth) { this.viewportWidth = width }
        if (height > 0 && height !== this.viewportHeight) { this.viewportHeight = height }
      }).onDisAppear(() => this.pause())
  }
}
