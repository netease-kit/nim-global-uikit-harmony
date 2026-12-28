import { MessageContentParams } from '../model/MessageRouteParams'

/** 相册归属与返回定位分别传稳定ID，嵌套合并不串入外层或原会话图片。 */
export class MediaPreviewRouteParams extends MessageContentParams {
  galleryParentMessageClientId: string
  constructor(conversationId: string, messageClientId: string, sourceMessageClientId: string,
    galleryParentMessageClientId: string) {
    super(conversationId, messageClientId, sourceMessageClientId)
    this.galleryParentMessageClientId = galleryParentMessageClientId
  }
}
