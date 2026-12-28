interface MentionEnvelope { yxAitMsg?: Record<string, Object> }

/** 国内协议按账号键或ait_all判断被@，不把普通文本中的@误判成协议。 */
export function mentionsAccount(extension: string | undefined, accountId: string): boolean {
  if (!extension || !accountId) { return false }
  try {
    const blocks = (JSON.parse(extension) as MentionEnvelope)?.yxAitMsg
    return !!blocks && typeof blocks === 'object' && !Array.isArray(blocks) &&
      Object.keys(blocks).some((key: string): boolean => key === accountId || key === 'ait_all')
  } catch (_) { return false }
}
