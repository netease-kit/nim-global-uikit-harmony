import fs from '@ohos.file.fs'
import { fileUri } from '@kit.CoreFileKit'
import { media } from '@kit.MediaKit'
import { image } from '@kit.ImageKit'

const videoThumbnails: Map<string, Promise<string>> = new Map<string, Promise<string>>()
let thumbnailSerial: number = 0

/** 与旧nimkit一致：有效本地路径先转file URI，不能把另一台设备的path交给Image。 */
export function localMediaDisplayUri(source: string): string {
  if (!source || /^https?:\/\//i.test(source)) { return '' }
  try {
    if (!fs.accessSync(source)) { return '' }
    return source.startsWith('file://') ? source : fileUri.getUriFromPath(source)
  } catch (_) { return '' }
}

/** SDK封面无法显示时沿旧UIKit的远端首帧规则回退，不加载视频原片到Image。 */
export function videoFrameFallbackUrl(url: string): string {
  return /^https?:\/\//i.test(url) ? `${url}${url.includes('?') ? '&' : '?'}vframe=1` : ''
}

/** 本地视频首帧仅用于展示缓存，不写SDK附件或MessageModel。 */
export async function localVideoThumbnail(source: string, cacheDir: string, messageId: string,
  width: number, height: number): Promise<string> {
  const local = localMediaDisplayUri(source)
  if (!local || !cacheDir) { return '' }
  let sourceKey = 0
  for (let index = 0; index < source.length; index++) { sourceKey = (sourceKey * 31 + source.charCodeAt(index)) >>> 0 }
  const name = messageId.replace(/[^a-zA-Z0-9_-]/g, '_')
  const path = `${cacheDir}/os-video-${name}-${sourceKey}-${width}x${height}.jpg`
  const cached = localMediaDisplayUri(path)
  if (cached) { return cached }
  const pending = videoThumbnails.get(path)
  if (pending) { return pending }
  const operation = writeVideoThumbnail(local, path, width, height)
  videoThumbnails.set(path, operation)
  try { return await operation }
  finally { if (videoThumbnails.get(path) === operation) { videoThumbnails.delete(path) } }
}

async function writeVideoThumbnail(local: string, path: string, width: number, height: number): Promise<string> {
  const temporaryPath = `${path}.${++thumbnailSerial}.tmp`
  let inputFd = -1
  let outputFd = -1
  let generator: media.AVImageGenerator | undefined
  let frame: image.PixelMap | undefined
  let packer: image.ImagePacker | undefined
  try {
    inputFd = fs.openSync(local, fs.OpenMode.READ_ONLY).fd
    generator = await media.createAVImageGenerator()
    generator.fdSrc = { fd: inputFd, offset: 0, length: fs.statSync(local).size }
    frame = await generator.fetchFrameByTime(0, media.AVImageQueryOptions.AV_IMAGE_QUERY_NEXT_SYNC, { width, height })
    outputFd = fs.openSync(temporaryPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC).fd
    packer = image.createImagePacker()
    await packer.packToFile(frame, outputFd, { format: 'image/jpeg', quality: 85 })
    fs.closeSync(outputFd)
    outputFd = -1
    fs.renameSync(temporaryPath, path)
    return fileUri.getUriFromPath(path)
  } catch (_) {
    try { if (fs.accessSync(temporaryPath)) { fs.unlinkSync(temporaryPath) } } catch (_) {}
    return ''
  } finally {
    try { await packer?.release() } catch (_) {}
    try { await frame?.release() } catch (_) {}
    try { await generator?.release() } catch (_) {}
    try { if (outputFd >= 0) { fs.closeSync(outputFd) } } catch (_) {}
    try { if (inputFd >= 0) { fs.closeSync(inputFd) } } catch (_) {}
  }
}
