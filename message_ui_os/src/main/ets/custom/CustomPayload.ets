/** 仅定义UIKit自有协议；SDK实体保持原生。101和102均使用旧版data包裹。 */
export interface MergeAbstract { senderNick: string; content: string; userAccId: string }
export interface MergePayload {
  type?: number
  sessionId?: string
  sessionName?: string
  url?: string
  md5?: string
  depth?: number
  abstracts?: MergeAbstract[]
  messageId?: string
}
export interface MultiLineData { title: string; body: string }
interface MergeEnvelope { type: number; messageType?: string; data?: MergePayload }
interface MultiLineEnvelope { type: number; data?: MultiLineData }

export function parseMerge(raw?: string): MergePayload | undefined {
  if (!raw) { return undefined }
  try {
    const value = JSON.parse(raw) as MergeEnvelope
    if (value.type !== 101 || !value.data || typeof value.data !== 'object' || Array.isArray(value.data)) { return undefined }
    return value.data
  } catch (error) { return undefined }
}
export function parseMultiLine(raw?: string): MultiLineData | undefined {
  if (!raw) { return undefined }
  try {
    const value = JSON.parse(raw) as MultiLineEnvelope
    if (value.type === 102 && value.data && typeof value.data.title === 'string' && typeof value.data.body === 'string') {
      return value.data
    }
  } catch (error) {}
  return undefined
}
export function mergeRaw(data: MergePayload): string {
  const envelope: MergeEnvelope = { type: 101, messageType: 'custom', data: data }
  return JSON.stringify(envelope)
}
