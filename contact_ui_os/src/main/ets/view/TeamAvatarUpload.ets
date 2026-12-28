import { image } from '@kit.ImageKit'
import { fileIo } from '@kit.CoreFileKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { ChatCore } from '@nimkit-overseas/chat_core_os'

let avatarSerial: number = 0

/** 系统相册内保留拍照入口，不经过自绘默认头像选择页。 */
export async function pickTeamAvatarPhoto(): Promise<string> {
  const options = new photoAccessHelper.PhotoSelectOptions()
  options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
  options.maxSelectNumber = 1
  options.isPhotoTakingSupported = true
  const result = await new photoAccessHelper.PhotoViewPicker().select(options)
  return result.photoUris[0] ?? ''
}

/** 先按头像尺寸解码，再编码JPEG；不用原尺寸无损PNG上传照片。 */
export async function uploadTeamAvatarUri(uri: string, cacheDir: string, accountId: string,
  pageCurrent: () => boolean = () => true): Promise<string> {
  const identity = ChatCore.sdk
  const current = (): boolean => {
    try { return pageCurrent() && accountId.length > 0 && ChatCore.sdk === identity && ChatCore.sdk.loginService.getLoginUser() === accountId }
    catch (_) { return false }
  }
  if (!uri || !cacheDir || !current()) { throw new Error('Avatar session changed') }
  const path = `${cacheDir}/os-team-avatar-${Date.now()}-${++avatarSerial}.jpg`
  let sourceFile: fileIo.File | undefined
  let file: fileIo.File | undefined
  let source: image.ImageSource | undefined
  let pixels: image.PixelMap | undefined
  let packer: image.ImagePacker | undefined
  try {
    sourceFile = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
    source = image.createImageSource(sourceFile.fd)
    const info = await source.getImageInfo()
    if (!current() || info.size.width <= 0 || info.size.height <= 0) { throw new Error('Invalid avatar image') }
    const scale = Math.min(1, 512 / Math.max(info.size.width, info.size.height))
    pixels = await source.createPixelMap({ desiredSize: {
      width: Math.max(1, Math.round(info.size.width * scale)), height: Math.max(1, Math.round(info.size.height * scale)) } })
    if (!current()) { throw new Error('Avatar session changed') }
    file = await fileIo.open(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
    packer = image.createImagePacker()
    await packer.packToFile(pixels, file.fd, { format: 'image/jpeg', quality: 85 })
    await fileIo.close(file)
    file = undefined
    if (!current()) { throw new Error('Avatar session changed') }
    const task = ChatCore.sdk.storageService!.createUploadFileTask({ filePath: path, sceneName: 'nim_default_profile_icon' })
    if (!task) { throw new Error('Avatar upload task unavailable') }
    const url = await ChatCore.sdk.storageService!.uploadFile(task, (_progress: number) => {})
    if (!current() || !url) { throw new Error('Avatar session changed') }
    return url
  } finally {
    if (file) { try { await fileIo.close(file) } catch (_) {} }
    if (packer) { try { await packer.release() } catch (_) {} }
    if (pixels) { try { await pixels.release() } catch (_) {} }
    if (source) { try { await source.release() } catch (_) {} }
    if (sourceFile) { try { await fileIo.close(sourceFile) } catch (_) {} }
    try { await fileIo.unlink(path) } catch (_) {}
  }
}
