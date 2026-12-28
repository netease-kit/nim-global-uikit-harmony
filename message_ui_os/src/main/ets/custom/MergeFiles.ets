import { common } from '@kit.AbilityKit'
import fs from '@ohos.file.fs'
import Hash from '@ohos.file.hash'
import { V2NIMMessage, V2NIMUser } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { MergePayload, mergeRaw } from './CustomPayload'
import { MergeProtocol } from './MergeProtocol'

/** 合并文件协议与缓存；不是SDK请求的通用转发层。 */
export class MergeFiles {
  private static readonly downloads: Map<string, Promise<V2NIMMessage[]>> = new Map()

  static async create(context: common.Context, messages: V2NIMMessage[], users: Map<string, V2NIMUser>,
    sessionName: string, summary: (message: V2NIMMessage) => string): Promise<V2NIMMessage> {
    const encoded = MergeProtocol.encode(messages, users, summary)
    const path = context.cacheDir + '/novachat_merge_out_' + Date.now() + '_' + Math.floor(Math.random() * 100000)
    try {
      const file = await fs.open(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC)
      try { await fs.write(file.fd, encoded.content) } finally { await fs.close(file) }
      const digest = (await Hash.hash(path, 'md5')).toLowerCase()
      if (!ChatCore.sdk.storageService) { throw new Error('Storage service unavailable') }
      const task = ChatCore.sdk.storageService!.createUploadFileTask({ filePath: path, sceneName: 'nim_default_im' })
      if (!task) { throw new Error('Merge upload task unavailable') }
      const url = await ChatCore.sdk.storageService!.uploadFile(task, () => {})
      if (!url) { throw new Error('Merge upload returned empty URL') }
      const data: MergePayload = { url: url, md5: digest, depth: encoded.depth, abstracts: encoded.abstracts,
        sessionId: ChatCore.sdk.conversationIdUtil.parseConversationTargetId(messages[0].conversationId),
        sessionName: sessionName }
      const history = context.resourceManager.getStringSync($r('app.string.os_chat_history').id)
      return ChatCore.sdk.messageCreator.createCustomMessage('[' + history + ']' + (messages[0].text || ''), mergeRaw(data))
    } finally {
      try { await fs.unlink(path) } catch (error) {}
    }
  }

  static load(context: common.Context, payload: MergePayload): Promise<V2NIMMessage[]> {
    if (!payload.url || !payload.md5 || !/^[a-fA-F0-9]{32}$/.test(payload.md5) ||
      !Number.isInteger(payload.depth) || (payload.depth ?? 0) < 1 || (payload.depth ?? 0) > 3) {
      return Promise.reject(new Error('Invalid merge attachment'))
    }
    const key = context.cacheDir + '/novachat_merge_' + payload.md5.toLowerCase()
    const existing = MergeFiles.downloads.get(key)
    if (existing) { return existing }
    const operation = MergeFiles.readOrDownload(key, payload.url, payload.md5).finally(() => {
      MergeFiles.downloads.delete(key)
    })
    MergeFiles.downloads.set(key, operation)
    return operation
  }

  private static async readOrDownload(path: string, url: string, md5: string): Promise<V2NIMMessage[]> {
    if (await fs.access(path)) {
      try { return await MergeFiles.decodeFile(path, md5) } catch (error) {
        try { await fs.unlink(path) } catch (unlinkError) {}
      }
    }
    try {
      if (!ChatCore.sdk.storageService) { throw new Error('Storage service unavailable') }
      await ChatCore.sdk.storageService!.downloadFile(url, path, () => {})
      return await MergeFiles.decodeFile(path, md5)
    } catch (error) {
      try { await fs.unlink(path) } catch (unlinkError) {}
      throw error as Error
    }
  }

  private static async decodeFile(path: string, md5: string): Promise<V2NIMMessage[]> {
    const digest = await Hash.hash(path, 'md5')
    if (digest.toLowerCase() !== md5.toLowerCase()) { throw new Error('Merge MD5 mismatch') }
    return MergeProtocol.decode(await fs.readText(path))
  }
}
