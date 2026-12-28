import { V2NIMMessageVideoAttachment } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { MessageMediaSize } from './MessagePresentation'
import { localVideoThumbnail, videoFrameFallbackUrl } from './MediaDisplaySource'

/** 全屏首帧沿原附件比例限长边；尺寸未知时由SDK按默认单边取帧，不强制方图。 */
export function videoPreviewCoverSize(width: number, height: number): MessageMediaSize {
  if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) {
    return new MessageMediaSize(0, 0)
  }
  const scale = Math.min(1, 960 / Math.max(width, height))
  return new MessageMediaSize(Math.max(1, Math.ceil(width * scale)), Math.max(1, Math.ceil(height * scale)))
}

/** 只返回页面显示URI；列表封面、SDK原对象及数据层均不回写。 */
export async function videoPreviewPoster(model: MessageModel, cacheDir: string): Promise<string> {
  const attachment = model.message.attachment as V2NIMMessageVideoAttachment | undefined
  const size = videoPreviewCoverSize(attachment?.width ?? 0, attachment?.height ?? 0)
  return videoPoster(model, cacheDir, size.width, size.height)
}

/** 列表与全屏共享取帧顺序，各自传入目标尺寸；不复用可能变形的通用方图。 */
export async function videoPoster(model: MessageModel, cacheDir: string, width: number, height: number): Promise<string> {
  if (width > 0 && height > 0) {
    const local = await localVideoThumbnail(model.localMediaUri || model.file?.path || '', cacheDir,
      model.message.messageClientId, width, height)
    if (local) { return local }
  }
  const attachment = model.message.attachment
  if (attachment) {
    try {
      const cover = await ChatCore.sdk.storageUtil?.getVideoCoverUrl(attachment, { width, height })
      if (cover?.url) { return cover.url }
    } catch (error) {}
  }
  return videoFrameFallbackUrl(model.file?.url ?? '')
}
