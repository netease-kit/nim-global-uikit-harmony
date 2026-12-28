import { OsEmojiCatalog } from '@nimkit-overseas/chat_core_os'
import { ReactionCount } from '../model/MessageModel'
import { reactionLayoutWidth, reactionBadgeWidth } from './ReactionLayout'

/** 气泡与外侧评论共用三档尺寸，保证数字位数与换行边界一致。 */
export function reactionItemWidth(row: ReactionCount, maxWidth: number): number {
  return reactionBadgeWidth(row.count, Math.max(1, maxWidth - 4))
}
export function reactionWidths(rows: ReactionCount[], maxWidth: number): number[] {
  return [32].concat(rows.filter((row: ReactionCount): boolean => OsEmojiCatalog.byIndex(row.index) !== undefined)
    .map((row: ReactionCount): number => reactionItemWidth(row, maxWidth) + 4))
}
export function messageReactionWidth(rows: ReactionCount[], maxWidth: number): number {
  return reactionLayoutWidth(reactionWidths(rows, maxWidth), maxWidth)
}
