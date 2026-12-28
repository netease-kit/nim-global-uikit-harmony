import { COMPOSER_PANEL_HEIGHT } from './ComposerPanelLayout'
import { LengthMetrics } from '@kit.ArkUI'
import { OsEmoji, OsEmojiCatalog, OsIcon, OsUiState } from '@nimkit-overseas/chat_core_os'
import { ChatSession, ComposerPanel } from '../state/ChatSession'
import { MessageState } from '../state/MessageState'

/** 输入扩展仅投影现有能力，表情token和评论index沿用SDK目录。 */
@ComponentV2
export struct ComposerPanels {
  @Param @Require session: ChatSession
  @Event onEmoji: (emoji: OsEmoji) => void = () => {}
  @Event onBackspace: () => void = () => {}
  @Event onPanelChange: (panel: ComposerPanel) => void = () => {}
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local emojiColumns: number = 7
  @Local emojiGroup: number = 0
  @Local picking: boolean = false
  private readonly emojiGroups: number[] = [0]
  private active: boolean = false
  private generation: number = 0
  aboutToAppear(): void { this.active = true }
  aboutToDisappear(): void { this.active = false; this.generation++ }
  private insert(emoji: OsEmoji): void {
    if (this.session.inputAllowed) { this.onEmoji(emoji) }
  }
  private backspace(): void {
    if (this.session.inputAllowed) { this.onBackspace() }
  }
  private async chooseAttachment(file: boolean): Promise<void> {
    if (!this.active || this.picking || !this.session.inputAllowed) { return }
    const token = ++this.generation
    this.picking = true
    const session = this.session
    // 选择附件时立即收起 More 面板；发送完成也不得反向覆盖用户期间打开的键盘或其它面板状态。
    this.onPanelChange(ComposerPanel.None)
    try {
      if (file) { await this.state.chooseFile(session) } else { await this.state.chooseMedia(session) }
    } catch (_) { session.actionFailed = true }
    finally {
      if (this.active && token === this.generation) { this.picking = false }
    }
  }
  @Builder
  private attachment(source: Resource, label: Resource, actionEnabled: boolean, onPress: () => void) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 12 }) {
        Column() {
          OsIcon({ source: source, iconSize: 36, tint: $r('app.color.os_text_primary') })
        }.width(64).height(64).alignItems(HorizontalAlign.Center).borderRadius(20).backgroundColor($r('app.color.os_surface'))
          .justifyContent(FlexAlign.Center)
        Column() {
          Text(label).fontSize(12).lineHeight(17).fontColor($r('app.color.os_text_primary')).maxLines(2).textAlign(TextAlign.Center)
        }.width('100%').height(34)
      }.width('100%').height(128).alignItems(HorizontalAlign.Center).justifyContent(FlexAlign.Start)
    }.width('25%').height(128).padding(0).backgroundColor(Color.Transparent)
      .enabled(actionEnabled && !this.picking).onClick(onPress)
  }
  @Builder
  private emojiGrid(items: OsEmoji[]) {
    Grid() {
      ForEach(items, (emoji: OsEmoji) => {
        GridItem() {
          Button({ type: ButtonType.Normal }) {
            Image(emoji.icon).width(32).height(32).draggable(false).hitTestBehavior(HitTestMode.None)
          }.width('100%').height(44).padding(0).backgroundColor(Color.Transparent).focusOnTouch(false)
            .enabled(this.session.inputAllowed).accessibilityText(emoji.token).onClick(() => this.insert(emoji))
        }.height(44)
      }, (emoji: OsEmoji): string => emoji.index.toString())
    }.columnsTemplate('1fr '.repeat(this.emojiColumns).trim()).height(Math.ceil(items.length / this.emojiColumns) * 44)
      .width('100%').scrollBar(BarState.Off)
      .direction(this.ui.direction)
      .onAreaChange((_old: Area, area: Area) => {
        const width = Number(area.width)
        if (width > 0) { this.emojiColumns = Math.max(1, Math.min(7, Math.floor(width / 44))) }
      })
  }
  @Builder
  private emojiGroupButton(group: number) {
    Button({ type: ButtonType.Circle }) {
      Image($r('app.media.os_emoji_group')).width(28).height(28).objectFit(ImageFit.Contain).draggable(false)
    }.width(40).height(40).padding(0).backgroundColor(Color.Transparent).focusOnTouch(false)
      .opacity(this.emojiGroup === group ? 1 : 0.45)
      .accessibilityText($r('app.string.os_msg_emoji'))
      .onClick(() => { this.emojiGroup = group })
  }
  @Builder
  private emojiBackspace() {
    Button({ type: ButtonType.Circle }) {
      Image($r('app.media.os_emoji_backspace')).width(28).height(22).objectFit(ImageFit.Contain).draggable(false)
    }.width(40).height(40).padding(0).backgroundColor(Color.Transparent).focusOnTouch(false)
      .enabled(this.session.inputAllowed)
      .accessibilityText($r('app.string.os_msg_backspace'))
      .onClick(() => { this.backspace() })
  }
  @Builder
  private emojiBottomBar() {
    Row() {
      Row({ space: 4 }) {
        ForEach(this.emojiGroups, (group: number) => {
          this.emojiGroupButton(group)
        }, (group: number): string => group.toString())
      }.layoutWeight(1).justifyContent(FlexAlign.Start)
      this.emojiBackspace()
    }.direction(this.ui.direction).width('100%').height(44).padding({ start: LengthMetrics.vp(14), end: LengthMetrics.vp(14) })
  }
  @Builder
  private emojiPanel() {
    Column() {
      Scroll() {
        this.emojiGrid(OsEmojiCatalog.input())
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
        .padding({ start: LengthMetrics.vp(14), end: LengthMetrics.vp(14), top: LengthMetrics.vp(8), bottom: LengthMetrics.vp(4) })
      this.emojiBottomBar()
    }.height(COMPOSER_PANEL_HEIGHT).width('100%')
      .backgroundColor($r('app.color.os_composer_background')).borderRadius({ topLeft: 24, topRight: 24 })
  }
  build() {
    Column() {
      if (this.session.inputAllowed && this.session.panel === ComposerPanel.Attachments) {
        Column() {
          Row() {
            this.attachment($r('app.media.os_attachment_album'), $r('app.string.os_team_album'), this.state.platform.chooseMedia !== undefined,
              () => { this.chooseAttachment(false) })
            this.attachment($r('app.media.os_attachment_file'), $r('app.string.os_msg_file'), this.state.platform.chooseFile !== undefined,
              () => { this.chooseAttachment(true) })
          }.direction(this.ui.direction).width('100%').padding({ start: LengthMetrics.vp(2.5), end: LengthMetrics.vp(3.5) })
        }.height(COMPOSER_PANEL_HEIGHT).padding({ top: 20, bottom: 4 })
          .transition(TransitionEffect.move(TransitionEdge.BOTTOM).combine(TransitionEffect.OPACITY))
      } else if (this.session.inputAllowed && this.session.panel === ComposerPanel.Emoji) { this.emojiPanel() }
    }.width('100%')
  }
}
