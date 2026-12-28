/** V2NIMMessageType 的协议值；纯权限规则不依赖平台运行时。 */
export function canCopy(messageType: number, recalled: boolean, customType: number = 0): boolean {
  return !recalled && (messageType === 0 || (messageType === 100 && customType === 102))
}
export function canForward(messageType: number, recalled: boolean, failed: boolean, customType: number = 0): boolean {
  return !recalled && !failed && (messageType !== 100 ? [0, 1, 3, 4, 6].includes(messageType) : [101, 102].includes(customType))
}
export function canReact(messageType: number, recalled: boolean, failed: boolean): boolean {
  return !recalled && !failed && [0, 1, 2, 3, 4, 6, 12, 100].includes(messageType)
}
export function canRecall(isSelf: boolean, recalled: boolean, failed: boolean,
  createTime: number, now: number, recallWindow: number, messageType: number = 0): boolean {
  return messageType !== 12 && isSelf && !recalled && !failed && now >= createTime && now - createTime < recallWindow
}
export function toggleSelection(selected: string[], id: string, cap: number): string[] {
  if (selected.includes(id)) { return selected.filter((item: string): boolean => item !== id) }
  return selected.length < cap ? selected.concat(id) : selected.slice()
}
/** 101历史包可包含语音和话单；其嵌套层数沿用旧协议上限3。 */
export function canMergeForward(messageType: number, recalled: boolean, failed: boolean, depth: number): boolean {
  return !recalled && !failed && depth < 3 && [0, 1, 2, 3, 4, 6, 12, 100].includes(messageType)
}
export function canReply(messageType: number, recalled: boolean, sendingState: number): boolean {
  return !recalled && sendingState === 1 && [0, 1, 2, 3, 4, 6, 100].includes(messageType)
}
export function canSave(messageType: number, recalled: boolean, sendingState: number): boolean {
  return canReply(messageType, recalled, sendingState)
}
export function canSelect(recalled: boolean, sendingState: number, unfinished: boolean = false): boolean {
  return !recalled && sendingState !== 3 && !unfinished
}
