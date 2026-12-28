import { OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { systemDateTime } from '@kit.BasicServicesKit'
import { voiceWaveformHeight, voiceWaveformBars, voiceWaveformBarCount, voicePlaceholderBars,
  voiceLoadingDelay, voiceLoadingHeight, VOICE_LOADING_HALF_CYCLE_MS, VOICE_WAVEFORM_BAR_WIDTH, VOICE_WAVEFORM_BAR_GAP } from '../media/VoiceWaveformRules'
import { MessageState } from '../state/MessageState'
import { TimelineLayout } from './TimelineLayout'
import { MessageModel } from '../model/MessageModel'
import { voiceContentWidth, voiceDurationText, voicePlaybackRatio, voicePlaybackTime, voicePlayheadX } from './MessagePresentation'
import { VoiceProgressMotion, VoicePlaybackTimeline, voiceWaveformRevealX } from './VoiceProgressMotion'

/** 保留波形；细游标、明暗和计时只消费原生播放/SDK上传进度。 */
@ComponentV2
export struct VoiceMessageBody {
  @Param @Require model: MessageModel
  @Param maxWidth: number = 330
  @Param bubbleStyle: boolean = true
  @Param forceIncoming: boolean = false
  @Event onOpen: (model: MessageModel) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Local waveformWidth: number = 0
  @Local drawingRatio: number = 0
  @Local waveformLoading: boolean = false
  @Local loadingHigh: boolean = false
  @Local waveformSettled: boolean = true
  @Local settlingHeights: number[] = []
  private loadingStartedAt: number = 0
  private visible: boolean = false
  private viewportVisible: boolean = false
  private loadingGeneration: number = 0
  private waveformRequest?: () => void
  private motion: VoiceProgressMotion = new VoiceProgressMotion()
  private playback: VoicePlaybackTimeline = new VoicePlaybackTimeline()

  aboutToAppear(): void { this.visible = true; this.motion.reset(); this.playback.reset(); this.synchronize() }
  aboutToDisappear(): void { this.waveformRequest?.(); this.waveformRequest = undefined; this.visible = false; this.viewportVisible = false; this.synchronizeLoading(); this.motion.reset(); this.playback.reset(); this.drawingRatio = 0 }

  @Monitor('model', 'model.audioWaveform')
  private waveformChanged(): void { this.synchronizeLoading() }

  @Monitor('model', 'model.playing', 'model.audioPositionMs', 'model.audioDurationMs', 'model.transferProgress', 'model.message')
  private progressChanged(): void { this.synchronize() }

  private synchronize(reflow: boolean = false): void {
    if (!this.visible) { return }
    if (!this.uploading()) {
      const plan = this.playback.plan(this.model.message.messageClientId, this.model.playing,
        this.model.audioPositionMs, this.model.audioDurationMs,
        systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, false), reflow)
      if (!plan.restart) { return }
      // 原生插值直接接续当前显示值，不清零、不等待idle，也不提前跑到整段末尾。
      this.getUIContext().animateTo({ duration: plan.duration, curve: Curve.Linear }, () => { this.drawingRatio = plan.to })
      return
    }
    const ratio = this.progress()
    const phase = 'upload'
    const duration = this.motion.durationFor(`${this.model.message.messageClientId}:${phase}`, this.active(), ratio,
      systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, false))
    if (duration < 0) { return }
    this.getUIContext().animateTo({ duration: duration, curve: Curve.Linear }, () => { this.drawingRatio = ratio })
  }

  private outgoing(): boolean { return this.model.message.isSelf && !this.forceIncoming }
  private uploading(): boolean {
    return this.model.message.isSelf && !this.model.playing && this.model.message.sendingState === 3 && this.model.transferProgress > 0 && this.model.transferProgress < 100
  }
  private active(): boolean { return this.model.playing || this.uploading() }
  private progress(): number {
    return this.uploading() ? voicePlaybackRatio(this.model.transferProgress, 100) :
      voicePlaybackRatio(this.model.audioPositionMs, this.model.audioDurationMs)
  }
  private revealX(): number {
    return voiceWaveformRevealX(this.drawingRatio, this.waveformWidth, this.ui.direction === Direction.Rtl)
  }
  private tint(): ResourceColor {
    return this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_link')
  }

  private synchronizeLoading(): void {
    const loading = this.visible && this.viewportVisible && this.model.audioWaveform.length === 0
    if (loading === this.waveformLoading) { return }
    const generation = ++this.loadingGeneration
    const settle = !loading && this.waveformLoading && this.visible && this.viewportVisible && this.model.audioWaveform.length > 0
    if (settle) {
      const elapsed = systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, false) - this.loadingStartedAt
      this.settlingHeights = Array.from({ length: voiceWaveformBarCount(this.waveformWidth) },
        (_value: number, index: number): number => this.loadingHigh ? voiceLoadingHeight(index, elapsed) : 4)
    }
    this.waveformSettled = !settle
    this.waveformLoading = loading
    this.loadingHigh = false
    if (loading) {
      this.getUIContext().postFrameCallback(new TimelineLayout(() => {
        if (generation === this.loadingGeneration && this.waveformLoading && this.visible && this.viewportVisible) {
          this.loadingStartedAt = systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE, false)
          this.loadingHigh = true
        }
      }))
    } else if (settle) {
      this.getUIContext().postFrameCallback(new TimelineLayout(() => {
        if (generation === this.loadingGeneration && !this.waveformLoading) { this.waveformSettled = true }
      }))
    }
  }
  private waveformHeight(index: number): number {
    return this.waveformSettled ? voiceWaveformHeight(this.bars[index]) : this.settlingHeights[index] ?? 4
  }
  private barScale(): number { return this.waveformLoading ? (this.loadingHigh ? 0.75 : 1 / 6) : 1 }
  private barAnimation(index: number): AnimateParam {
    if (this.waveformLoading) {
      return this.loadingHigh ? { duration: VOICE_LOADING_HALF_CYCLE_MS, delay: voiceLoadingDelay(index),
        iterations: -1, playMode: PlayMode.Alternate, curve: Curve.EaseInOut } : { duration: 0 }
    }
    return { duration: 240, curve: Curve.EaseOut }
  }

  @Computed get bars(): number[] {
    const count = voiceWaveformBarCount(this.waveformWidth)
    return this.model.audioWaveform.length > 0 ? voiceWaveformBars(this.model.audioWaveform, count) :
      voicePlaceholderBars(this.model.message.messageClientId, count)
  }
  @Computed get barIndexes(): number[] { return this.bars.map((_value: number, index: number): number => index) }
  @Builder
  private waveform() {
    Row({ space: VOICE_WAVEFORM_BAR_GAP }) {
      ForEach(this.barIndexes, (index: number) => {
        if (this.waveformLoading) {
          // 加载节点独占循环动画；完成后销毁，不让无限动画残留在真实柱上。
          Blank().height(24).width(VOICE_WAVEFORM_BAR_WIDTH).borderRadius(1).backgroundColor(this.tint())
            .scale({ y: this.barScale() }).animation(this.barAnimation(index))
        } else {
          Blank().height(this.waveformHeight(index)).width(VOICE_WAVEFORM_BAR_WIDTH).borderRadius(1).backgroundColor(this.tint())
            .animation({ duration: 240, iterations: 1, playMode: PlayMode.Normal, curve: Curve.EaseOut })
        }
      }, (index: number): string => index.toString())
    }.direction(this.ui.direction).width(this.waveformWidth).constraintSize({ minWidth: this.waveformWidth })
      .height(28).alignItems(VerticalAlign.Center).justifyContent(FlexAlign.Center)
  }

  build() {
    Row({ space: 6 }) {
      OsIcon({ source: this.model.playing ? $r('app.media.os_pause') : $r('app.media.os_play'), iconSize: 20, tint: this.tint() })
      Stack({ alignContent: Alignment.TopStart }) {
        Row() { this.waveform() }.width('100%').height(28).opacity(this.active() ? 0.35 : 1)
        Column() {
          Row() { this.waveform() }.width(this.waveformWidth).constraintSize({ minWidth: this.waveformWidth })
            .direction(Direction.Ltr).height(28)
            .translate({ x: -this.revealX() })
        }.direction(Direction.Ltr).width(this.waveformWidth).height(28).alignItems(HorizontalAlign.Start).clip(true)
          .translate({ x: this.revealX() })
        Column() {}.id(`voice-playhead-${this.model.message.messageClientId}`).width(1).height(28).borderRadius(0.5)
          .backgroundColor(this.tint()).opacity(this.active() ? 1 : 0)
          .translate({ x: voicePlayheadX(this.drawingRatio, this.waveformWidth, this.ui.direction === Direction.Rtl), y: 0 })
      }.id(`voice-waveform-${this.model.message.messageClientId}`).direction(Direction.Ltr).height(28).layoutWeight(1).clip(true)
        .onAreaChange((_old: Area, area: Area) => {
          const width = Number(area.width)
          if (width > 0 && width !== this.waveformWidth) { this.waveformWidth = width; this.synchronize(true) }
        })
      Text(this.model.playing ? voicePlaybackTime(this.model.audioPositionMs) : voiceDurationText(this.model.duration))
        .fontSize(14).lineHeight(20).width(32).textAlign(this.ui.direction === Direction.Rtl ? TextAlign.End : TextAlign.Start).maxLines(1).direction(Direction.Ltr)
        .fontColor(this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_text_secondary'))
    }.direction(this.ui.direction).width(voiceContentWidth(this.model.duration, this.maxWidth)).height(32)
      .onVisibleAreaChange([0], (visible: boolean): void => {
        this.viewportVisible = visible
        this.synchronizeLoading()
        this.waveformRequest?.(); this.waveformRequest = undefined
        if (visible) { this.waveformRequest = MessageState.shared.platform.requestWaveform?.(this.model) }
      })
      .onClick(() => this.onOpen(this.model))
  }
}
