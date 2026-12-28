import { OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { MessageBody } from './MessageBody'
import { messagePinPreview } from '../logic/MessagePinPresentation'

/** 文本保持摘要；非文本复用聊天消息正文，按接收方逻辑展示。 */
@ComponentV2
export struct MessagePinPreview {
  @Param model: MessageModel | undefined = undefined
  @Param maxWidth: number = 330
  @Event onOpen: (model: MessageModel) => void = () => {}
  @Event onLink: (url: string) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared

  build() {
    if (this.model && this.model.message.messageType !== 0) {
      MessageBody({ model: this.model, maxWidth: this.maxWidth, bubbleStyle: false, forceIncoming: true,
        onOpen: (target: MessageModel) => this.onOpen(target), onLink: (url: string) => this.onLink(url) })
    } else {
      Text(messagePinPreview(this.model)).fontSize(15).lineHeight(23)
        .fontColor($r('app.color.os_pin_preview_text')).width('100%').direction(this.ui.direction).textAlign(TextAlign.Start)
        .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).wordBreak(WordBreak.BREAK_WORD)
        .onClick(() => { if (this.model) { this.onOpen(this.model) } })
    }
  }
}
