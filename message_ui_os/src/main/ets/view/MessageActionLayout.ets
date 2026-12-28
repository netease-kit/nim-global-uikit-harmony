/** 只保存展示布局，不持有消息或SDK数据。坐标均相对于聊天覆盖层。 */
export interface MessageActionLayoutInput {
  viewportWidth: number
  viewportHeight: number
  bubbleX: number
  bubbleY: number
  bubbleWidth: number
  bubbleHeight: number
  reactionHeight: number
  menuHeight: number
  secondaryHeight: number
  outgoing: boolean
  rtl: boolean
  reactionExpanded?: boolean
}

export class MessageActionPlacement {
  bubbleX: number = 12
  bubbleTop: number = 12
  bubbleHeight: number = 0
  reactionLeft: number = 12
  reactionTop: number = 12
  reactionHeight: number = 0
  reactionWidth: number = 378
  menuLeft: number = 12
  menuTop: number = 12
  menuWidth: number = 160
  menuViewportHeight: number = 272
  secondaryLeft: number = 176
  secondaryTop: number = 12
  secondaryWidth: number = 150
  secondaryViewportHeight: number = 222
}

/** 优先原位；只有边界阻挡才移动。短窗口限制菜单视窗，菜单内容仍可原生滚动。 */
export function placeMessageActions(input: MessageActionLayoutInput): MessageActionPlacement {
  const result = new MessageActionPlacement()
  const edge = 12
  const width = Math.max(48, input.viewportWidth)
  const height = Math.max(96, input.viewportHeight)
  result.reactionWidth = Math.max(0, Math.min(width - edge * 2, input.outgoing && !input.reactionExpanded ? 350 : width))
  result.reactionLeft = input.outgoing && !input.rtl ? width - edge - result.reactionWidth : edge
  result.reactionHeight = input.reactionHeight > 0 ?
    Math.min(input.reactionHeight, Math.max(0, height - edge * 2 - 32 - 48 - 24)) : 0
  const reactionGap = result.reactionHeight > 0 ? 12 : 0
  const availableMenuHeight = Math.max(48, height - edge * 2 - result.reactionHeight - reactionGap - 12 - Math.min(32, input.bubbleHeight))
  result.menuViewportHeight = Math.min(input.menuHeight, availableMenuHeight)
  result.secondaryViewportHeight = Math.min(input.secondaryHeight, availableMenuHeight)
  const menuGroupHeight = Math.max(result.menuViewportHeight, result.secondaryViewportHeight)
  const maxBubbleHeight = Math.max(1, height - edge * 2 - result.reactionHeight - reactionGap -
    menuGroupHeight - 12)
  result.bubbleHeight = Math.min(Math.max(1, input.bubbleHeight), maxBubbleHeight)
  const minimumTop = edge + result.reactionHeight + reactionGap
  const maximumTop = height - edge - menuGroupHeight - 12 - result.bubbleHeight
  result.bubbleTop = Math.max(minimumTop, Math.min(input.bubbleY, maximumTop))
  result.bubbleX = Math.max(edge, Math.min(input.bubbleX, width - edge - input.bubbleWidth))
  result.reactionTop = result.bubbleTop - reactionGap - result.reactionHeight
  const menuGroupTop = result.bubbleTop + result.bubbleHeight + 12
  result.menuTop = menuGroupTop + menuGroupHeight - result.menuViewportHeight
  result.menuWidth = Math.min(160, (width - edge * 2 - 4) / 2)
  result.secondaryWidth = Math.min(150, (width - edge * 2 - 4) / 2)
  const groupWidth = result.menuWidth + (input.secondaryHeight > 0 ? result.secondaryWidth + 4 : 0)
  const atRight = input.outgoing !== input.rtl
  const groupLeft = Math.max(edge, Math.min(atRight ? input.bubbleX + input.bubbleWidth - groupWidth :
    input.bubbleX, width - edge - groupWidth))
  result.menuLeft = input.rtl && input.secondaryHeight > 0 ? groupLeft + result.secondaryWidth + 4 : groupLeft
  result.secondaryLeft = input.rtl ? groupLeft : groupLeft + result.menuWidth + 4
  result.secondaryTop = menuGroupTop + menuGroupHeight - result.secondaryViewportHeight
  return result
}

export class MessageFlyShift {
  x: number
  y: number
  constructor(x: number, y: number) { this.x = x; this.y = y }
}

/** 长按浮层从原消息气泡位置起飞到排布结果的位移；原位排布时为零，不做动画。 */
export function messageFlyShift(originX: number, originY: number, targetX: number, targetY: number): MessageFlyShift {
  return new MessageFlyShift(originX - targetX, originY - targetY)
}

/** 长按浮层气泡飞入／飞回时长（毫秒）；关闭时按此时长后卸载浮层。 */
export const MESSAGE_FLY_DURATION: number = 220
