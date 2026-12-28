import { ColorMetrics, LengthMetricsUnit } from '@kit.ArkUI'
import { OsUiState } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { receiptReadRatio, receiptSectorPath, receiptIsRead, receiptRingPath } from './MessagePresentation'

/** 已发送/部分已读由Canvas画圆形进度；读完使用最新设计的绿色单勾SVG。 */
@ComponentV2
export struct MessageReadState {
  @Param @Require model: MessageModel
  @Param group: boolean = false
  @Event onReceipt: (model: MessageModel) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  private settings: RenderingContextSettings = new RenderingContextSettings(true)
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings, LengthMetricsUnit.PX)
  private ready: boolean = false

  private isRead(): boolean {
    return receiptIsRead(this.group, this.model.p2pRead, this.model.receipt?.readCount, this.model.receipt?.unreadCount)
  }

  @Monitor('model', 'model.receipt', 'model.p2pRead', 'group', 'ui.revision')
  private repaint(): void {
    if (!this.ready) { return }
    const scale = this.getUIContext().vp2px(1)
    this.context.clearRect(0, 0, 16 * scale, 16 * scale)
    this.context.lineWidth = scale
    if (this.isRead()) { return }
    const green = ColorMetrics.resourceColor($r('app.color.os_receipt_green')).color
    const receipt = this.model.receipt
    const ring = new Path2D(receiptRingPath(scale))
    this.context.fillStyle = ColorMetrics.resourceColor($r('app.color.os_receipt_background')).color
    this.context.fill(ring)
    this.context.strokeStyle = green
    this.context.stroke(ring)
    const sector = receiptSectorPath(this.group && receipt ? receiptReadRatio(receipt.readCount, receipt.unreadCount) : 0, scale)
    if (sector) {
      this.context.fillStyle = green
      this.context.fill(new Path2D(sector))
    }
  }

  @Builder
  private glyph() {
    if (this.isRead()) {
      Image($r('app.media.os_msg_receipt_read')).width(16).height(16).objectFit(ImageFit.Contain)
        .hitTestBehavior(HitTestMode.None)
    } else {
      Canvas(this.context).width(16).height(16).hitTestBehavior(HitTestMode.None)
        .onReady(() => { this.ready = true; this.repaint() })
        .onAppear(() => this.repaint())
    }
  }

  build() {
    if (this.group) {
      Button({ type: ButtonType.Normal }) { this.glyph() }
        .width(16).height(16).padding(0).backgroundColor(Color.Transparent).stateEffect(false)
        .accessibilityText($r('app.string.os_msg_read_receipts')).onClick(() => this.onReceipt(this.model))
    } else {
      Column() { this.glyph() }.width(16).height(16)
        .accessibilityText(this.model.p2pRead ? $r('app.string.os_read') : $r('app.string.os_msg_sent'))
    }
  }
}
