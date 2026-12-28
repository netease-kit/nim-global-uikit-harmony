import { V2NIMUserStatus } from '@nimsdk/base'

interface ContactOnlineExtension {
  online?: number[]
}

/** 复用旧版协议：服务端多端聚合优先，缺少有效聚合时只回退当前事件。 */
export function resolveContactOnline(statuses: V2NIMUserStatus[], accountId: string): boolean | undefined {
  if (!accountId) { return undefined }
  let latest: V2NIMUserStatus | undefined = undefined
  for (const status of statuses) {
    if (status.accountId === accountId && (latest === undefined || status.publishTime >= latest.publishTime)) {
      // 同时间戳使用数组后项；原生缓存没有独立到达顺序，不能再推导端间时序。
      latest = status
    }
  }
  if (latest === undefined) { return undefined }
  if (latest.serverExtension) {
    try {
      const extension = JSON.parse(latest.serverExtension) as ContactOnlineExtension
      if (extension !== undefined && extension !== null && typeof extension === 'object' && Array.isArray(extension.online)) {
        return extension.online.length > 0
      }
    } catch (_error) {
      // 无效扩展继续使用该事件的标准在线类型。
    }
  }
  return latest.statusType === 1
}
