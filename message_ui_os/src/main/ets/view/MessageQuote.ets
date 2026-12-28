import { LengthMetrics } from '@kit.ArkUI'
import { OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { MessageMedia } from './MessageMedia'
import { parseGuess } from '../custom/GuessPayload'
import { guessLabel } from './GuessMessageBody'

/** 输入态没有引用线；发送态媒体位于姓名下方，引用线覆盖整块高度。 */
@ComponentV2
export struct MessageQuote {
  @Param model: MessageModel | undefined = undefined
  @Param dismissible: boolean = false
  @Param outgoing: boolean = false
  @Param maxWidth: number = 330
  @Event onDismiss: () => void = () => {}
  @Event onLocate: (model: MessageModel) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared

  private summary(): ResourceStr {
    if (!this.model || this.model.recalled) { return $r('app.string.os_msg_reply_unavailable') }
    if (this.model.multiLine) { return this.model.copyText }
    if (this.model.message.messageType === 0) { return this.model.message.text ?? '' }
    if (this.model.message.messageType === 1) { return $r('app.string.os_msg_photo') }
    if (this.model.message.messageType === 2) { return $r('app.string.os_msg_voice') }
    if (this.model.message.messageType === 3) { return $r('app.string.os_msg_video') }
    if (this.model.message.messageType === 4) { return $r('app.string.os_msg_location') }
    if (this.model.message.messageType === 6) { return this.model.file?.name || $r('app.string.os_msg_file') }
    if (this.model.message.messageType === 12) {
      return this.model.call?.type === 2 ? $r('app.string.os_msg_video_call') : $r('app.string.os_msg_voice_call')
    }
    if (this.model.merge) { return $r('app.string.os_msg_chat_history') }
    const guess = this.model.message.messageType === 100 ? parseGuess(this.model.message.attachment?.raw) : undefined
    if (guess !== undefined) { return guessLabel(guess) }
    return this.model.customSummary || this.model.message.text || $r('app.string.os_msg_attachment')
  }
  private locate(): void {
    // 撤回占位仍有稳定消息ID；仅原消息已丢失时禁止定位。
    if (this.model) { this.onLocate(this.model) }
  }
  private hasThumbnail(): boolean {
    return !!this.model && !this.model.recalled && (this.model.message.messageType === 1 || this.model.message.messageType === 3)
  }

  private textWidth(): number { return Math.max(24, this.maxWidth - 12) }

  @Builder
  private sentQuote() {
    Row({ space: 6 }) {
      Blank().width(2).height(this.hasThumbnail() ? 52 : 28).borderRadius(4).margin({ start: LengthMetrics.vp(2) })
        .backgroundColor(this.outgoing ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_quote_incoming_line'))
      Column({ space: 4 }) {
        if (this.model && !this.model.recalled) {
          Text(`${this.model.senderName}:`).fontSize(12).lineHeight(14).fontWeight(FontWeight.Normal)
            .fontColor(this.outgoing ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_secondary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: this.textWidth() }).textAlign(TextAlign.Start)
        }
        if (this.model && this.hasThumbnail()) {
          MessageMedia({ model: this.model, mediaWidth: 32, mediaHeight: 32, cornerRadius: 8, quoted: true,
            compactOverlay: true }).hitTestBehavior(HitTestMode.None)
        } else {
        Text(this.summary()).fontSize(12).lineHeight(14)
          .fontColor(this.outgoing ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_secondary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: this.textWidth() }).textAlign(TextAlign.Start)
        }
      }.alignItems(HorizontalAlign.Start)
    }.direction(this.ui.direction).height(this.hasThumbnail() ? 64 : 40).constraintSize({ maxWidth: this.maxWidth })
      .onClick(() => this.locate())
  }

  @Builder
  private composerQuote() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        if (this.model && !this.model.recalled) {
          Text($r('app.string.os_msg_replying_to', this.model.senderName)).fontSize(12).lineHeight(16)
            .fontColor($r('app.color.os_text_secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Start).width('100%')
        }
        Text(this.summary()).fontSize(12).lineHeight(16).fontColor($r('app.color.os_text_secondary')).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Start).width('100%')
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      if (this.model && this.hasThumbnail()) {
        MessageMedia({ model: this.model, mediaWidth: 32, mediaHeight: 32, cornerRadius: 8, quoted: true, compactOverlay: true }).hitTestBehavior(HitTestMode.None)
      }
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: $r('app.media.os_close'), iconSize: 16, tint: $r('app.color.os_text_secondary') })
      }.width(32).height(32).padding(0).backgroundColor(Color.Transparent).focusOnTouch(false)
        .accessibilityText($r('app.string.os_cancel')).onClick(() => this.onDismiss())
    }.direction(this.ui.direction).width('100%').height(49).backgroundColor(Color.Transparent)
  }

  build() {
    if (this.dismissible) { this.composerQuote() } else { this.sentQuote() }
  }
}
