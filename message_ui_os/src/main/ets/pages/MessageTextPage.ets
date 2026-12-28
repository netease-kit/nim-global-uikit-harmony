import { pasteboard } from '@kit.BasicServicesKit'
import { ChatRouteParams, OsEmpty, OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { MessageState } from '../state/MessageState'
import { MessageBody } from '../view/MessageBody'
import { MessagePageHeader } from '../view/MessagePageHeader'

@Builder
export function MessageTextPageBuilder() { MessageTextPage() }

/** 只读展示原MessageModel，路由只传ID，不生成消息或复制SDK DTO。 */
@ComponentV2
export struct MessageTextPage {
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local model?: MessageModel
  @Local contentWidth: number = 330
  private stack: NavPathStack = new NavPathStack()

  private load(params: ChatRouteParams): void {
    const session = this.state.session(params?.conversationId ?? '')
    this.model = session.messages.find((model: MessageModel): boolean =>
      model.message.messageClientId === params?.messageClientId && (model.message.messageType === 0 || !!model.multiLine))
  }
  private async copy(): Promise<void> {
    const model = this.model
    if (!model || model.recalled) { return }
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, model.copyText))
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_msg_action_failed') })
    }
  }

  build() {
    NavDestination() {
      Column() {
        MessagePageHeader({ title: $r('app.string.os_message'), caption: this.model?.senderName ?? '', onBack: () => this.stack.pop() })
        if (this.model && !this.model.recalled) {
          Scroll() {
            Column() {
              MessageBody({ model: this.model, maxWidth: this.contentWidth, bubbleStyle: false, historyContent: true,
                textSelectable: true, onLink: (url: string) => { this.state.openLink(url) } })
            }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
              .onAreaChange((_old: Area, area: Area) => {
                const width = Math.max(24, Number(area.width) - 32)
                if (width !== this.contentWidth) { this.contentWidth = width }
              })
          }.width('100%').layoutWeight(1).align(Alignment.TopStart).scrollBar(BarState.Off)
          Button($r('app.string.os_msg_copy')).height(44).margin({ top: 8, bottom: 16 })
            .fontColor($r('app.color.os_link')).backgroundColor(Color.Transparent).onClick(() => { this.copy() })
        } else {
          OsEmpty({ title: $r('app.string.os_msg_reply_unavailable') }).layoutWeight(1)
        }
      }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => {
      this.stack = context.pathStack
      this.load(context.pathInfo.param as ChatRouteParams)
    })
  }
}
