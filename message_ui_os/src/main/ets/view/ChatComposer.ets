import { voiceWaveformHeight, voiceWaveformBars, voiceWaveformBarCount,
  VOICE_WAVEFORM_BAR_WIDTH, VOICE_WAVEFORM_BAR_GAP } from '../media/VoiceWaveformRules'
import { LengthMetrics } from '@kit.ArkUI'
import { pasteboard } from '@kit.BasicServicesKit'
import { OsEmoji, OsEmojiCatalog, OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { ChatSession, ComposerPanel } from '../state/ChatSession'
import { MessageState } from '../state/MessageState'
import { composerBottomPadding } from './ComposerPanelLayout'
import { ComposerPanels } from './ComposerPanels'
import { MentionPicker } from './MentionPicker'
import { MessageQuote } from './MessageQuote'
import { voiceDurationText } from './MessagePresentation'
import { ComposerEditorController } from './ComposerEditorController'
import { ComposerDocument, ComposerPart, ComposerEdit } from './ComposerDocument'

/** 编辑／提交唯一入口。键盘布局由系统RESIZE负责，不计算键盘高度。 */
@ComponentV2
export struct ChatComposer {
  @Param @Require session: ChatSession
  @Param @Require controller: ComposerEditorController
  @Param @Require inputId: string
  @Param keyboardVisible: boolean = false
  @Local finishingRecording: boolean = false
  @Local recordingWidth: number = 0
  @Local editorHeight: number = 40
  @Local placeholderVisible: boolean = true
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Event onPanelChange: (panel: ComposerPanel) => void = () => {}
  @Event onEditing: (editing: boolean) => void = () => {}
  @Event onSubmitted: () => void = () => {}
  @Event onReapply: () => void = () => {}

  aboutToDisappear(): void { this.controller.detach() }

  @Monitor('session.draft', 'session.mentions')
  private synchronizeDraft(): void {
    this.controller.setMentions(this.session.mentions, $r('app.color.os_link'))
    this.controller.synchronize(this.session.draft, this.session.cursorPosition)
    this.placeholderVisible = this.session.draft.length === 0
  }

  @Monitor('session.inputAllowed', 'ui.revision')
  private editorStyleChanged(): void { this.controller.setColor(this.iconTint()) }

  private applyEdit(edit: ComposerEdit): void {
    if (!this.session.inputAllowed) { return }
    this.session.updateDraft(edit.text)
    this.session.cursorPosition = edit.cursor
    this.state.typing(this.session)
  }

  private insertEmoji(emoji: OsEmoji): void {
    if (!this.session.inputAllowed) { return }
    this.applyEdit(this.controller.insert(emoji.token))
  }

  private deleteEmoji(): void {
    if (!this.session.inputAllowed) { return }
    this.applyEdit(this.controller.backspace())
  }

  private editorChanged(rangeAfter: TextRange): void {
    if (!this.session.inputAllowed) { return }
    const text = this.controller.nativeChanged(rangeAfter.end)
    this.refreshPlaceholder()
    if (text !== undefined) { this.applyEdit(new ComposerEdit(text, this.controller.cursorPosition)) }
  }

  private refreshPlaceholder(): void {
    if (!this.controller.isReady) { this.placeholderVisible = this.session.draft.length === 0; return }
    this.placeholderVisible = !this.controller.native.getSpans().some((span: RichEditorTextSpanResult | RichEditorImageSpanResult): boolean => {
      const value = (span as RichEditorTextSpanResult).value
      return typeof value === 'string' ? value.length > 0 : true
    })
  }

  private copySelection(cut: boolean): void {
    if (!this.session.inputAllowed) { return }
    const text = this.controller.selectedText()
    if (!text) { return }
    try {
      pasteboard.getSystemPasteboard().setDataSync(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text))
      if (cut) { this.applyEdit(this.controller.insert('')) }
    } catch (_) { this.session.actionFailed = true }
  }

  private draftParts(): ComposerPart[] {
    return ComposerDocument.parse(this.session.draft, OsEmojiCatalog.tokens()).parts
  }

  @Monitor('session.inputAllowed')
  private enforceInputGate(): void {
    if (!this.session.inputAllowed) {
      this.controller.stopEditing()
      this.onPanelChange(ComposerPanel.None)
      this.state.finishRecording(this.session, true)
    }
  }
  private togglePanel(panel: ComposerPanel): void {
    if (!this.session.inputAllowed) { return }
    if (panel === ComposerPanel.Emoji && this.session.panel === ComposerPanel.Emoji) { this.resumeEditing(); return }
    this.controller.stopEditing()
    if (this.session.recordingHeld) { this.state.finishRecording(this.session, true) }
    this.onPanelChange(this.session.panel === panel ? ComposerPanel.None : panel)
  }
  private submit(): void {
    if (!this.session.inputAllowed) { return }
    if (this.state.sdkReady) {
      this.state.sendText(this.session).then((sent: boolean) => { if (sent) { this.onSubmitted() } })
    }
  }
  private resumeEditing(): void {
    if (!this.session.inputAllowed) { return }
    this.onPanelChange(ComposerPanel.None)
    this.getUIContext().getFocusController().requestFocus(this.inputId)
    this.controller.caretPosition(this.session.cursorPosition)
  }
  @Monitor('session.recordingSeconds')
  private recordingLimit(): void {
    if (this.session.recording && this.session.recordingSeconds >= 60) { this.finishRecord(false) }
  }
  private record(): void {
    if (!this.session.inputAllowed) { return }
    this.finishingRecording = false
    this.controller.stopEditing()
    this.onPanelChange(ComposerPanel.None)
    this.state.startRecording(this.session).then(() => {
      if (!this.session.recording) { this.session.recordingHeld = false }
    })
  }
  private finishRecord(cancel: boolean): void {
    if (this.finishingRecording) { return }
    const discard = cancel || this.session.recordingSeconds < 1
    this.finishingRecording = true
    this.state.finishRecording(this.session, discard).then(() => {
      if (!discard && !this.session.actionFailed) { this.onSubmitted() }
    }).catch(() => { this.session.actionFailed = true }).finally(() => { this.finishingRecording = false })
  }

  @Builder
  private iconButton(source: Resource, label: Resource, onPress: () => void, panel: ComposerPanel | undefined = undefined, buttonWidth: number = 36) {
    Button({ type: ButtonType.Circle }) {
      OsIcon({ source: panel === ComposerPanel.Emoji ? (this.session.panel === ComposerPanel.Emoji ?
        $r('app.media.os_composer_keyboard') : $r('app.media.os_composer_emoji')) : source,
        iconSize: 24, tint: this.iconTint(panel !== undefined && this.session.panel === panel) })
    }.id(panel === ComposerPanel.Emoji ? 'composer-emoji-toggle' : 'composer-microphone')
      .width(buttonWidth).height(40).backgroundColor(Color.Transparent).focusOnTouch(false)
      .enabled(this.session.inputAllowed)
      .accessibilityText(panel === ComposerPanel.Emoji ? (this.session.panel === ComposerPanel.Emoji ? $r('app.string.os_msg_keyboard') : $r('app.string.os_msg_emoji')) : label)
      .accessibilityChecked(panel === ComposerPanel.Emoji && this.session.panel === ComposerPanel.Emoji).onClick(onPress)
  }

  private iconTint(active: boolean = false): ResourceColor {
    return !this.session.inputAllowed ? $r('app.color.os_composer_disabled_foreground') :
      active ? $r('app.color.os_link') : $r('app.color.os_text_primary')
  }

  @Computed get recordingBars(): number[] { return voiceWaveformBars(this.session.recordingWaveform, voiceWaveformBarCount(this.recordingWidth)) }
  @Computed get recordingIndexes(): number[] { return this.recordingBars.map((_value: number, index: number): number => index) }
  @Builder
  private recording() {
    Row({ space: 5 }) {
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: $r('app.media.os_delete'), iconSize: 18, tint: $r('app.color.os_link') })
      }.width(32).height(32).backgroundColor($r('app.color.os_background')).focusOnTouch(false)
        .accessibilityText($r('app.string.os_cancel')).onClick(() => this.finishRecord(true))
      Row({ space: VOICE_WAVEFORM_BAR_GAP }) {
        ForEach(this.recordingIndexes, (index: number) => {
          Blank().id(`recording-meter-${index}`).width(VOICE_WAVEFORM_BAR_WIDTH).height(voiceWaveformHeight(this.recordingBars[index])).borderRadius(1)
            .backgroundColor($r('app.color.os_on_bubble_outgoing'))
            .animation({ duration: 100, curve: Curve.Linear })
        }, (index: number): string => index.toString())
      }.layoutWeight(1).height(32).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
        .onAreaChange((_old: Area, area: Area) => { this.recordingWidth = Number(area.width) })
      Text(this.session.recordingSeconds < 1 ? '0:00' : voiceDurationText(this.session.recordingSeconds))
        .fontSize(14).fontColor($r('app.color.os_on_bubble_outgoing'))
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: $r('app.media.os_send'), iconSize: 18, tint: $r('app.color.os_link') })
      }.width(48).height(32).borderRadius(16).backgroundColor($r('app.color.os_background')).focusOnTouch(false)
        .enabled(this.session.recording && this.session.recordingSeconds >= 1 && !this.finishingRecording).accessibilityText($r('app.string.os_msg_send'))
        .onClick(() => this.finishRecord(false))
    }.direction(this.ui.direction).width('100%').height(40).padding(4).borderRadius(20)
      .backgroundColor($r('app.color.os_bubble_outgoing'))
  }

  @Builder
  private richEditor() {
    Stack({ alignContent: Alignment.TopStart }) {
      // API17没有RichEditor.maxLines，用同款文本/图片测量自然高度，原生编辑器负责超过136vp后的滚动。
      Text() {
        ForEach(this.draftParts(), (part: ComposerPart) => {
          if (part.image) {
            ImageSpan(OsEmojiCatalog.fromToken(part.text)?.icon).width(20).height(20).verticalAlign(ImageSpanAlignment.CENTER)
          } else { Span(part.text) }
        }, (part: ComposerPart, index: number): string => `${index}:${part.image}:${part.text}`)
        Span('\u200b')
      }.fontSize(14).lineHeight(24).wordBreak(WordBreak.BREAK_WORD).direction(this.ui.direction).textAlign(TextAlign.Start)
        .width('100%').padding({ left: 0, right: 0, top: 8, bottom: 8 })
        .constraintSize({ minHeight: 40, maxHeight: 136 }).opacity(0).hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no-hide-descendants')
        .onAreaChange((_old: Area, area: Area) => {
          const height = Math.max(40, Math.min(136, Number(area.height)))
          if (Number.isFinite(height) && height !== this.editorHeight) { this.editorHeight = height }
        })
      RichEditor({ controller: this.controller.native })
        .id(this.inputId).direction(this.ui.direction).enterKeyType(EnterKeyType.NEW_LINE)
        .placeholder(this.session.groupMuted ? $r('app.string.os_member_muted') : $r('app.string.os_msg_placeholder'),
          { font: { size: 14 }, fontColor: Color.Transparent })
        .enabled(this.session.inputAllowed).enablePreviewText(true)
        .backgroundColor(Color.Transparent).padding({ left: 0, right: 0, top: 8, bottom: 8 })
        .width('100%').height(this.editorHeight).position({ x: 0, y: 0 }).barState(BarState.Off)
        .onReady(() => {
          this.controller.setMentions(this.session.mentions, $r('app.color.os_link'))
          this.controller.attach(this.session.draft, this.session.cursorPosition, this.iconTint())
          this.refreshPlaceholder()
        })
        .onDisAppear(() => this.controller.detach())
        .onWillChange((value: RichEditorChangeValue): boolean => {
          return this.controller.isUpdating || (this.session.inputAllowed && this.controller.acceptChange(value))
        })
        .onDidChange((before: TextRange, after: TextRange) => {
          this.editorChanged(after)
        })
        .onIMEInputComplete(() => this.refreshPlaceholder())
        .onSelectionChange((range: RichEditorRange) => {
          const cursor = this.controller.selectionChanged(range.start ?? -1, range.end ?? -1)
          if (cursor !== undefined) { this.session.cursorPosition = cursor }
        })
        .onCopy((event: CopyEvent) => { event.preventDefault?.(); this.copySelection(false) })
        .onCut((event: CutEvent) => { event.preventDefault?.(); this.copySelection(true) })
        .onClick(() => { this.onPanelChange(ComposerPanel.None) })
        .onFocus(() => { this.onPanelChange(ComposerPanel.None) })
        .onEditingChange((editing: boolean) => {
          this.controller.editingChanged(editing)
          this.onEditing(editing)
        })
      if (this.placeholderVisible) {
        // 原生placeholder不支持行高；保留原生提示语义，用相同24vp行盒绘制居中的占位文字。
        Text(this.session.groupMuted ? $r('app.string.os_member_muted') : $r('app.string.os_msg_placeholder')).fontSize(14).lineHeight(24)
          .fontColor(this.session.inputAllowed ? $r('app.color.os_text_tertiary') : $r('app.color.os_composer_disabled_foreground'))
          .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%').height(40)
          .padding({ left: 0, right: 0, top: 8, bottom: 8 }).position({ x: 0, y: 0 })
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no-hide-descendants')
      }
    }.layoutWeight(1)
  }

  @Builder
  private editor() {
    Column({ space: 0 }) {
      if (this.session.reply) {
        MessageQuote({ model: this.session.reply, dismissible: true,
          onDismiss: () => { this.session.reply = undefined } })

      }
      if (this.session.recordingHeld || this.session.recording) {
        this.recording()
      } else {
        Row({ space: 0 }) {
          this.iconButton(this.session.panel === ComposerPanel.Emoji ? $r('app.media.os_composer_keyboard') :
            $r('app.media.os_composer_emoji'), this.session.panel === ComposerPanel.Emoji ?
            $r('app.string.os_msg_keyboard') : $r('app.string.os_msg_emoji'),
            () => this.togglePanel(ComposerPanel.Emoji), ComposerPanel.Emoji, 40)
          this.richEditor()
          if (this.session.draft.trim().length > 0) {
            Button() {
              OsIcon({ source: $r('app.media.os_send'), iconSize: 19, tint: this.session.inputAllowed ?
                $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_composer_disabled_foreground') })
            }.width(48).height(32).borderRadius(16).margin({ end: LengthMetrics.vp(4), bottom: LengthMetrics.vp(4) })
              .backgroundColor(this.session.inputAllowed ? $r('app.color.os_bubble_outgoing') : $r('app.color.os_composer_disabled_background')).focusOnTouch(false)
              .enabled(this.session.inputAllowed && !this.session.sending && this.state.sdkReady)
              .accessibilityText($r('app.string.os_msg_send')).onClick(() => this.submit())
          } else {
            Button({ type: ButtonType.Circle }) {
              OsIcon({ source: $r('app.media.os_composer_camera'), iconSize: 24, tint: this.iconTint() })
            }.width(36).height(40).backgroundColor(Color.Transparent).focusOnTouch(false)
              .enabled(this.session.inputAllowed && this.state.platform.captureMedia !== undefined)
              .accessibilityText($r('app.string.os_msg_shoot')).onClick(() => {
                this.controller.stopEditing(); this.state.captureMedia(this.session)
              })
            this.iconButton($r('app.media.os_composer_microphone'), $r('app.string.os_msg_voice'), () => this.record())
            Button({ type: ButtonType.Circle }) {
              OsIcon({ source: $r('app.media.os_composer_add'), iconSize: 24, tint: this.iconTint() })
                .rotate({ angle: this.session.panel === ComposerPanel.Attachments ? 45 : 0 })
                .animation({ duration: 180, curve: Curve.EaseInOut })
            }.width(36).height(40).backgroundColor(Color.Transparent).focusOnTouch(false)
              .enabled(this.session.inputAllowed)
              .accessibilityText(this.session.panel === ComposerPanel.Attachments ? $r('app.string.os_close') : $r('app.string.os_msg_attachment'))
              .onClick(() => this.togglePanel(ComposerPanel.Attachments))
          }
        }.direction(this.ui.direction).width('100%').alignItems(VerticalAlign.Bottom)
          .padding({ start: LengthMetrics.vp(0), end: LengthMetrics.vp(2) }).borderRadius(20)
          .backgroundColor(this.session.inputAllowed ? $r('app.color.os_composer_background') : $r('app.color.os_composer_disabled_background'))
      }
    }.padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(8), bottom: LengthMetrics.vp(composerBottomPadding(this.keyboardVisible, this.session.panel)) })
      .enabled(this.session.inputAllowed)
  }

  build() {
    Column() {
      if (this.session.inputAllowed) { MentionPicker({ session: this.session, onSelected: () => this.resumeEditing() }) }
      if (this.session.actionFailed && this.session.inputAllowed) {
        Text($r('app.string.os_msg_action_failed')).fontSize(12).fontColor($r('app.color.os_danger'))
          .padding({ top: 5, bottom: 3 }).width('100%').textAlign(TextAlign.Center)
      }
      if (this.session.inputAllowed || this.session.isGroup) {
        if (this.session.reply) { Divider().strokeWidth(0.5).color($r('app.color.os_border')) }
        this.editor()
        if (this.session.inputAllowed) { ComposerPanels({ session: this.session, onEmoji: (emoji: OsEmoji) => this.insertEmoji(emoji),
          onBackspace: () => this.deleteEmoji(), onPanelChange: (panel: ComposerPanel) => this.onPanelChange(panel) }) }
      } else {
        Text($r('app.string.os_msg_cannot_send')).fontSize(14).fontColor($r('app.color.os_text_tertiary'))
          .height(48).width('100%').textAlign(TextAlign.Center)
        if (!this.session.isGroup && !this.session.isFriend && !this.session.blocked) {
          Button($r('app.string.os_msg_reapply_friend')).fontSize(14).fontColor($r('app.color.os_link'))
            .height(40).backgroundColor(Color.Transparent).onClick(() => this.onReapply())
        }
      }
    }.width('100%')
  }
}
