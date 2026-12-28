import { FrameCallback } from '@kit.ArkUI'

/** API12：等本帧布局完成，避免在响应式数据尚未渲染时滚到旧底部。 */
export class TimelineLayout extends FrameCallback {
  private apply: () => void
  constructor(apply: () => void) { super(); this.apply = apply }
  onIdle(_timeLeftInNano: number): void { this.apply() }
}
