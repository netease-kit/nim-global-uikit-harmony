import { intl } from '@kit.LocalizationKit'

// 明确使用应用语言、公历；月份由系统标准语料提供，数字字段由下方0–9拼接。
const englishMonth = new intl.DateTimeFormat('en-US-u-ca-gregory-nu-latn', { month: 'short' })
const arabicMonth = new intl.DateTimeFormat('ar-u-ca-gregory-nu-latn', { month: 'short' })
const englishMonthLong = new intl.DateTimeFormat('en-US-u-ca-gregory-nu-latn', { month: 'long' })
const arabicMonthLong = new intl.DateTimeFormat('ar-u-ca-gregory-nu-latn', { month: 'long' })
const englishRelativeDay = new intl.RelativeTimeFormat('en-US', { numeric: 'auto' })
const arabicRelativeDay = new intl.RelativeTimeFormat('ar-u-nu-latn', { numeric: 'auto' })

/** 占位头像取资料名末两个Unicode字符，避免截断代理对；空名回退账号。 */
export function avatarInitials(name: string | undefined, accountId: string): string {
  const value = name && name.length > 0 ? name : accountId
  let start = value.length
  for (let count = 0; count < 2 && start > 0; count++) {
    const last = value.charCodeAt(--start)
    if (last >= 0xDC00 && last <= 0xDFFF && start > 0) {
      const previous = value.charCodeAt(start - 1)
      if (previous >= 0xD800 && previous <= 0xDBFF) { start-- }
    }
  }
  return value.substring(start)
}

/** 仅返回资源池下标；颜色由Core资源定义。 */
export function avatarColorIndex(accountId: string, count: number): number {
  if (count <= 0) {
    return 0
  }
  let hash = 0
  for (let index = 0; index < accountId.length; index++) {
    hash = (hash << 5) - hash + accountId.charCodeAt(index)
    hash = hash | 0
  }
  return Math.abs(hash % count)
}

function twoDigits(value: number): string {
  return value < 10 ? `0${value}` : value.toString()
}

function dateOf(timestamp: number): Date | undefined {
  if (!Number.isFinite(timestamp) || timestamp <= 0) { return undefined }
  const date = new Date(timestamp)
  return Number.isFinite(date.getTime()) ? date : undefined
}
function clock(date: Date): string { return `${twoDigits(date.getHours())}:${twoDigits(date.getMinutes())}` }
function sameDay(date: Date, today: Date): boolean {
  return date.getFullYear() === today.getFullYear() && date.getMonth() === today.getMonth() && date.getDate() === today.getDate()
}
function monthName(date: Date, language: string): string {
  return (language === 'ar' ? arabicMonth : englishMonth).format(date)
}
function yesterdayLabel(date: Date, today: Date, language: string): string {
  // 日历归一化同时处理跨月/跨年/闰年和23/25小时的夏令时日。
  const yesterday = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 1)
  if (language === 'zh-CN' || !sameDay(date, yesterday)) { return '' }
  if (language === 'ar') { return arabicRelativeDay.format(-1, 'day') }
  const label = englishRelativeDay.format(-1, 'day')
  return label.charAt(0).toUpperCase() + label.slice(1)
}

/** 日期与时刻用途分开；完整预览可要求保留年份，中文沿原绝对日期。 */
export function formatCalendarDate(timestamp: number, language: string = 'en', now: number = Date.now(), alwaysYear: boolean = false): string {
  const date = dateOf(timestamp)
  const today = dateOf(now)
  if (!date || !today) { return '' }
  const monthDay = `${date.getMonth() + 1}-${date.getDate()}`
  if (language === 'zh-CN') { return `${date.getFullYear()}-${monthDay}` }
  const year = alwaysYear || date.getFullYear() !== today.getFullYear()
  const month = monthName(date, language)
  if (language === 'ar') {
    return `${date.getDate()} ${month}${year ? ` ${date.getFullYear()}` : ''}`
  }
  return `${year ? `${date.getFullYear()} ` : ''}${month} ${date.getDate()}`
}

/** 会话等窄列表：当天只显示时分；英文/阿语往期只显示日期，中文原样。 */
export function formatConversationTime(timestamp: number, now: number = Date.now(), language: string = 'en'): string {
  const date = dateOf(timestamp)
  const today = dateOf(now)
  if (!date || !today) { return '' }
  if (sameDay(date, today)) { return clock(date) }
  if (language !== 'zh-CN') { return yesterdayLabel(date, today, language) || formatCalendarDate(timestamp, language, now) }
  const monthDay = `${date.getMonth() + 1}-${date.getDate()}`
  return date.getFullYear() !== today.getFullYear() ? `${date.getFullYear()}-${monthDay}` : `${monthDay} ${clock(date)}`
}

/** 聊天/合并记录仍保留时分；只统一日期部分，不修改五分钟分段。 */
export function formatChatTimestamp(timestamp: number, now: number = Date.now(), language: string = 'en'): string {
  const date = dateOf(timestamp)
  const today = dateOf(now)
  if (!date || !today) { return '' }
  if (sameDay(date, today)) { return clock(date) }
  if (language === 'zh-CN') {
    const day = `${date.getMonth() + 1}-${date.getDate()}`
    return `${date.getFullYear() !== today.getFullYear() ? `${date.getFullYear()}-` : ''}${day} ${clock(date)}`
  }
  return `${yesterdayLabel(date, today, language) || formatCalendarDate(timestamp, language, now)} ${clock(date)}`
}

/** 搜索媒体分组的完整月份名；当前年只显示月份，跨年补充年份。 */
export function formatMonthName(timestamp: number, language: string = 'en', now: number = Date.now()): string {
  const date = dateOf(timestamp)
  if (!date) { return '' }
  const current = dateOf(now)
  const sameYear = !!current && date.getFullYear() === current.getFullYear()
  if (language === 'zh-CN') {
    const month = `${date.getMonth() + 1}月`
    return sameYear ? month : `${date.getFullYear()}年${month}`
  }
  const month = (language === 'ar' ? arabicMonthLong : englishMonthLong).format(date)
  return sameYear ? month : `${month} ${date.getFullYear()}`
}

/** 月份标题仅展示，媒体分组仍使用原来的稳定年月key。 */
export function formatCalendarMonth(timestamp: number, language: string = 'en'): string {
  const date = dateOf(timestamp)
  if (!date) { return '' }
  return language === 'zh-CN' ? `${date.getFullYear()} / ${twoDigits(date.getMonth() + 1)}` :
    `${monthName(date, language)} ${date.getFullYear()}`
}
