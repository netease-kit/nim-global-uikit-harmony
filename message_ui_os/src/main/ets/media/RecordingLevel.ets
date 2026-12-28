/** 原生16位PCM峰值只投影为0~1显示强度；不保留、上传或改变录音内容。 */
export function normalizedRecordingLevel(amplitude: number): number {
  return Number.isFinite(amplitude) ? Math.sqrt(Math.max(0, Math.min(32767, amplitude)) / 32767) : 0
}
