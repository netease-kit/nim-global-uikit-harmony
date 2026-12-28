import { UIContext } from '@kit.ArkUI'
import { ComposerPanel } from '../state/ChatSession'

export const COMPOSER_PANEL_HEIGHT: number = 280

export function composerBottomPadding(keyboard: boolean, panel: ComposerPanel): number {
  return keyboard || panel !== ComposerPanel.None ? 8 : 12
}

export function composerPanelExtent(panel: ComposerPanel, keyboard: boolean): number {
  return (panel === ComposerPanel.None ? 0 : COMPOSER_PANEL_HEIGHT) + composerBottomPadding(keyboard, panel)
}

/** 先完成最终布局和边界对齐，再让输入条/玻璃/底部消息共用一个原生位移动画。不能在onSizeChange中嵌套启动。 */
export function animateComposerPanel(context: UIContext, delta: number, applyLayout: () => void,
  alignTimeline: () => void, applyOffset: (offset: number) => void): void {
  context.animateTo({ duration: 0 }, applyLayout)
  context.animateTo({ duration: 0 }, () => { alignTimeline(); applyOffset(delta) })
  context.animateTo({ duration: 180, curve: Curve.EaseOut }, () => { applyOffset(0) })
}
