/** Android Demo GuessAttachment: type=1, data.value: 1石头/2剪刀/3布。 */
interface GuessData { value: number }
interface GuessPayload { type: number; data?: GuessData }

export function parseGuess(raw?: string): number | undefined {
  if (!raw) { return undefined }
  try {
    const payload = JSON.parse(raw) as GuessPayload | null
    if (!payload || payload.type !== 1 || !payload.data || typeof payload.data !== 'object') { return undefined }
    const value = payload.data.value
    // 仅接管已定格式；缺失/非法value交回客户formatter，不能误吞同type扩展。
    return value === 1 || value === 2 || value === 3 ? value : undefined
  } catch (error) { return undefined }
}

export function guessRaw(value: number): string {
  if (value !== 1 && value !== 2 && value !== 3) { throw new Error('Invalid guess value') }
  const payload: GuessPayload = { type: 1, data: { value } }
  return JSON.stringify(payload)
}

/** 每次点击只抽一次；重试/接收/重绘读取已发送的value，不再随机。 */
export function randomGuess(random: number): number {
  const sample = Number.isFinite(random) && random >= 0 && random < 1 ? random : 0
  return Math.floor(sample * 3) + 1
}
