/** 全局vp坐标；只测量实际气泡，不包含头像、回执与评论。 */
export class MessageGeometry {
  x: number
  y: number
  width: number
  height: number
  maxWidth: number
  constructor(x: number = 0, y: number = 0, width: number = 0, height: number = 0, maxWidth: number = 330) {
    this.x = x
    this.y = y
    this.width = width
    this.height = height
    this.maxWidth = maxWidth
  }
}
