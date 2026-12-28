import { parseGuess } from '../custom/GuessPayload'
import { GuessMessageBody } from './GuessMessageBody'
import { OsIcon, OsUiState, OsEmojiCatalog } from '@nimkit-overseas/chat_core_os'
import { MessageModel, MergeAbstract } from '../model/MessageModel'
import { formatCallDuration } from '../logic/MessageBehavior'
import { fileMessageIcon } from '../logic/FileTypeIcon'
import { MessageTextPart, messageTextParts, fileSize } from '../logic/MessageText'
import { CustomMessageExtension } from '../custom/CustomMessageExtension'
import { standaloneEmoji, messageMediaSize, MessageMediaSize } from './MessagePresentation'
import { MessageMedia } from './MessageMedia'
import { VoiceMessageBody } from './VoiceMessageBody'
import { V2NIMMessageImageAttachment } from '@nimsdk/base'

/** 列表正文的阅读上限；历史包和独立详情始终展示完整文本。 */
const MESSAGE_TEXT_MAX_LINES: number = 10
const MESSAGE_TITLE_MAX_LINES: number = 2

@ComponentV2
export struct MessageBody {
  @Param @Require model: MessageModel
  @Param compact: boolean = false
  @Param maxWidth: number = 330
  @Param bubbleStyle: boolean = true
  @Param historyContent: boolean = false
  @Param forceIncoming: boolean = false
  @Param textSelectable: boolean = false
  @Event onOpen: (model: MessageModel) => void = () => {}
  @Event onLink: (url: string) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Local overflowing: boolean = false
  private bodyTextController: TextController = new TextController()
  private titleTextController: TextController = new TextController()

  private outgoing(): boolean { return this.model.message.isSelf && !this.forceIncoming }

  private textLineLimit(): number {
    return this.historyContent || (this.model.message.messageType !== 0 && !this.model.multiLine) ?
      2147483647 : MESSAGE_TEXT_MAX_LINES
  }
  private openText(title: boolean = false): void {
    if (this.historyContent || this.model.recalled) { return }
    this.measureOverflow(title ? this.model.multiLine?.title ?? '' : this.model.multiLine?.body ?? this.model.message.text ?? '', title)
    if (this.overflowing && (this.model.message.messageType === 0 || this.model.multiLine)) {
      this.onOpen(this.model)
    }
  }
  private measureOverflow(value: string, title: boolean = false): void {
    this.overflowing = false
    if (this.historyContent || !value) { return }
    try {
      // 读取已布局Text的真实行范围；ImageSpan在原生文本缓冲区只占一个位置。
      const layout = (title ? this.titleTextController : this.bodyTextController).getLayoutManager()
      const lines = layout.getLineCount()
      const limit = title ? MESSAGE_TITLE_MAX_LINES : this.textLineLimit()
      if (lines < limit) { return }
      if (lines > limit) { this.overflowing = true; return }
      const length = title ? value.length : messageTextParts(value, this.model.message.serverExtension)
        .reduce((total: number, part: MessageTextPart): number => total + (part.emoji ? 1 : part.text.length + (part.mention ? 2 : 0)), 0)
      const end = layout.getLineMetrics(lines - 1).endIndex
      this.overflowing = end >= 0 && end < length
    } catch (error) { this.overflowing = false }
  }

  @Builder
  private titleText(value: string) {
    Text(value, { controller: this.titleTextController }).fontSize(14).fontWeight(FontWeight.Medium)
      .fontColor(this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_text_primary'))
      .copyOption(this.textSelectable ? CopyOptions.InApp : CopyOptions.None)
      .maxLines(this.historyContent ? 2147483647 : MESSAGE_TITLE_MAX_LINES).textOverflow({ overflow: TextOverflow.Ellipsis })
      .wordBreak(WordBreak.BREAK_WORD).textAlign(TextAlign.Start).onClick(() => this.openText(true))
  }

  @Builder
  private richText(value: string) {
    Text(undefined, { controller: this.bodyTextController }) {
      ForEach(messageTextParts(value, this.model.message.serverExtension), (part: MessageTextPart) => {
        if (part.emoji) {
          ImageSpan(part.emoji.icon).width(20).height(20).verticalAlign(ImageSpanAlignment.CENTER)
        } else {
          Span(part.mention ? '\u00A0' + part.text + '\u00A0' : part.text).fontColor(part.link || part.mention ? (this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_link')) : (this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_text_primary')))
            .textBackgroundStyle({ color: part.mention ? (this.outgoing() && this.bubbleStyle ?
              $r('app.color.os_mention_outgoing_background') : $r('app.color.os_mention_incoming_background')) : Color.Transparent, radius: 5 })
            .onClick(() => { if (part.link) { this.onLink(part.text) } else { this.openText() } })
        }
      })
    }.fontSize(14).lineHeight(24).halfLeading(true).copyOption(this.textSelectable ? CopyOptions.InApp : CopyOptions.None)
      .maxLines(this.textLineLimit()).textOverflow({ overflow: TextOverflow.Ellipsis })
      .wordBreak(WordBreak.BREAK_WORD).textAlign(TextAlign.Start)
      .onClick(() => this.openText())
  }

  private mediaSize(): MessageMediaSize {
    const attachment = this.model.message.attachment as V2NIMMessageImageAttachment | undefined
    return messageMediaSize(attachment?.width ?? 0, attachment?.height ?? 0, this.maxWidth)
  }

  @Builder
  private mediaCard() {
    MessageMedia({ model: this.model, mediaWidth: this.mediaSize().width, mediaHeight: this.mediaSize().height,
      onOpen: (model: MessageModel) => this.onOpen(model) })
  }

  @Builder
  private audioCard() {
    VoiceMessageBody({ model: this.model, maxWidth: this.maxWidth, bubbleStyle: this.bubbleStyle,
      forceIncoming: this.forceIncoming,
      onOpen: (model: MessageModel) => this.onOpen(model) })
  }

  @Builder
  private fileCard() {
    Row({ space: 12 }) {
      Image(fileMessageIcon(this.model.file?.name, this.model.file?.ext))
        .width(36).height(36).objectFit(ImageFit.Contain).draggable(false)
      Column({ space: 5 }) {
        Text(this.model.file?.name || this.model.file?.ext || $r('app.string.os_msg_file'))
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_text_primary')))
          .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).ellipsisMode(EllipsisMode.CENTER)
        Text(fileSize(this.model.file?.size ?? 0)).fontSize(12).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_tertiary')))
          .direction(Direction.Ltr).textAlign(this.ui.direction === Direction.Rtl ? TextAlign.End : TextAlign.Start).width('100%')
        if (this.model.message.sendingState === 1 && this.model.transferProgress > 0 && this.model.transferProgress < 100) {
          Progress({ value: this.model.transferProgress, type: ProgressType.Linear }).width('100%').height(3)
        }
      }.direction(this.ui.direction).alignItems(HorizontalAlign.Start).layoutWeight(1)
      OsIcon({ source: $r('app.media.os_download'), iconSize: 18, tint: (this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_tertiary')) })
    }.direction(this.ui.direction).width(Math.min(224, this.maxWidth)).onClick(() => this.onOpen(this.model))
  }

  @Builder
  private locationCard() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        OsIcon({ source: $r('app.media.os_location'), iconSize: 24, tint: (this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_link')) })
        Text(this.model.location?.address ?? '').fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_text_primary'))).maxLines(3).layoutWeight(1)
      }.direction(this.ui.direction).width('100%')
      Text(`${this.model.location?.latitude ?? ''}, ${this.model.location?.longitude ?? ''}`)
        .fontSize(12).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_tertiary')))
    }.width(Math.min(224, this.maxWidth)).alignItems(HorizontalAlign.Start).onClick(() => this.onOpen(this.model))
  }

  @Builder
  private mergeCard() {
    Column({ space: 6 }) {
      Text(this.model.merge?.sessionName || $r('app.string.os_msg_chat_history'))
        .fontSize(14).fontWeight(FontWeight.Medium).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_text_primary'))).maxLines(1)
      ForEach(this.model.merge?.abstracts?.slice(0, 4) ?? [], (item: MergeAbstract) => {
        Text(`${item.senderNick || item.userAccId}: ${item.content}`)
          .fontSize(13).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_secondary'))).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      })
    }.direction(this.ui.direction).alignItems(HorizontalAlign.Start).width(Math.min(224, this.maxWidth))
      .padding({ left: this.ui.direction === Direction.Rtl ? 0 : 10, right: this.ui.direction === Direction.Rtl ? 10 : 0 })
      .border({ width: { left: this.ui.direction === Direction.Rtl ? 0 : 3, right: this.ui.direction === Direction.Rtl ? 3 : 0 },
        color: $r('app.color.os_msg_merge_line') })
      .onClick(() => this.onOpen(this.model))
  }

  @Builder
  private callCard() {
    Row({ space: 10 }) {
      OsIcon({ source: this.model.call?.type === 2 ? $r('app.media.os_video') : $r('app.media.os_audio'),
        iconSize: 24, tint: (this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_link')) })
      Column({ space: 3 }) {
        Text(this.model.call?.type === 2 ? $r('app.string.os_msg_video_call') : $r('app.string.os_msg_voice_call'))
          .fontSize(14).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_text_primary')))
        Text(this.model.call?.status === 1 ? $r('app.string.os_msg_call_ended') :
          this.model.call?.status === 2 ? $r('app.string.os_msg_call_cancelled') :
          this.model.call?.status === 3 ? $r('app.string.os_msg_call_declined') :
          this.model.call?.status === 5 ? $r('app.string.os_msg_call_busy') : $r('app.string.os_msg_missed_call'))
          .fontSize(12).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_secondary')))
        if (this.model.call?.status === 1 && (this.model.call?.durations.length ?? 0) > 0) {
          Text(formatCallDuration(this.model.call?.durations[0].duration ?? 0))
            .fontSize(12).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_secondary')))
        }
      }.alignItems(HorizontalAlign.Start)
    }.direction(this.ui.direction).onClick(() => this.onOpen(this.model))
  }

  build() {
    Column() {
      if (this.model.message.messageType === 0) {
        if (!this.historyContent && standaloneEmoji(this.model)) {
          if (OsEmojiCatalog.fromToken((this.model.message.text ?? '').trim())) {
            Image(OsEmojiCatalog.fromToken((this.model.message.text ?? '').trim())?.icon).width(48).height(48).padding(4).draggable(false)
          } else { Text(this.model.message.text ?? '').fontSize(36).lineHeight(40).width(48).height(48).textAlign(TextAlign.Center) }
        } else { this.richText(this.model.message.text ?? '') }
      } else if (this.model.message.messageType === 1) {
        this.mediaCard()
      } else if (this.model.message.messageType === 2) {
        if (this.historyContent) {
          Text($r('app.string.os_msg_voice_history', this.model.duration.toString())).fontSize(14).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_secondary')))
        } else { this.audioCard() }
      } else if (this.model.message.messageType === 3) {
        this.mediaCard()
      } else if (this.model.message.messageType === 4) {
        this.locationCard()
      } else if (this.model.message.messageType === 6) {
        this.fileCard()
      } else if (this.model.message.messageType === 12) {
        if (this.historyContent) {
          Text(this.model.call?.type === 2 ? $r('app.string.os_msg_video_call') : $r('app.string.os_msg_voice_call'))
            .fontSize(14).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_secondary')))
        } else { this.callCard() }
      } else if (this.model.merge) {
        this.mergeCard()
      } else if (this.model.multiLine) {
        Column({ space: 8 }) {
          this.titleText(this.model.multiLine?.title ?? '')
          this.richText(this.model.multiLine?.body ?? '')
        }.alignItems(HorizontalAlign.Start)
      } else if (this.model.message.messageType === 100 && parseGuess(this.model.message.attachment?.raw) !== undefined) {
        GuessMessageBody({ value: parseGuess(this.model.message.attachment?.raw) ?? 1 })
      } else if (this.model.customContent !== undefined && CustomMessageExtension.contentBuilder) {
        CustomMessageExtension.contentBuilder.builder(this.model.message, this.model.customContent ?? '')
      } else if (this.model.customContent !== undefined) {
        this.richText(this.model.customContent ?? this.model.customSummary)
      } else {
        Text(this.model.message.text || $r('app.string.os_msg_unsupported'))
          .fontSize(14).fontColor((this.outgoing() && this.bubbleStyle ? $r('app.color.os_quote_outgoing_text') : $r('app.color.os_text_secondary'))).copyOption(CopyOptions.None)
      }
    }.direction(this.ui.direction).alignItems(HorizontalAlign.Start).constraintSize({ maxWidth: this.maxWidth })
  }
}
