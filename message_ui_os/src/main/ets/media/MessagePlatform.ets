import picker from '@ohos.file.picker'
import fs from '@ohos.file.fs'
import Hash from '@ohos.file.hash'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { common, abilityAccessCtrl, Permissions } from '@kit.AbilityKit'
import { sceneMap } from '@kit.MapKit'
import { media } from '@kit.MediaKit'
import { image } from '@kit.ImageKit'
import { camera, cameraPicker } from '@kit.CameraKit'
import { fileUri } from '@kit.CoreFileKit'
import { filePreview } from '@kit.PreviewKit'
import { systemShare } from '@kit.ShareKit'
import { dataSharePredicates, uniformTypeDescriptor } from '@kit.ArkData'
import { V2NIMMessage, V2NIMMessageFileAttachment } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import { MessageModel } from '../model/MessageModel'
import { ChatSession } from '../state/ChatSession'
import { MessagePlatformHooks, MessageState } from '../state/MessageState'
import { elapsedSeconds, isRemoteMediaSource, mediaExtension } from './MediaHelpers'
import { normalizedRecordingLevel } from './RecordingLevel'
import { VoiceWaveform } from './VoiceWaveform'

interface MediaInfo { duration: number; width: number; height: number }
interface LocalFile { path: string; name: string }

export interface MessageMediaHooks extends MessagePlatformHooks {
}

/** 系统媒体与 SDK Creator 的薄边界；不缓存 SDK / Service，不依赖旧版 UIKit。 */
export class MessagePlatform {
  private static recorder?: media.AVRecorder
  private static recordFd: number = -1
  private static recordPath: string = ''
  private static recordStartAt: number = 0
  private static recordPeaks: number[] = []
  private static recordStartPromise?: Promise<boolean>
  private static recordTimer?: number
  private static recordSession?: ChatSession
  private static recordingCancelled: boolean = false
  private static recordFinishing: boolean = false
  private static player?: media.AVPlayer
  private static playerFd: number = -1
  private static playingModel?: MessageModel
  private static playerSerial: number = 0
  private static playerReady?: () => void
  private static playerTimer?: number
  private static downloads: Map<string, Promise<string>> = new Map<string, Promise<string>>()
  private static lifetime: number = 0

  static create(context: common.Context, state: MessageState): MessageMediaHooks {
    return {
      chooseMedia: async (session: ChatSession): Promise<boolean> => {
        const epoch = MessagePlatform.lifetime
        const account = ChatCore.sdk.loginService.getLoginUser()
        const current = (): boolean => !!account && account === ChatCore.sdk.loginService.getLoginUser() &&
          epoch === MessagePlatform.lifetime && session.inputAllowed
        if (!current()) { return false }
        const sources = await MessagePlatform.pickMediaSelection(photoAccessHelper.PhotoViewMIMETypes.IMAGE_VIDEO_TYPE, 9)
        if (sources.length === 0 || !current()) { return false }
        let failure: Error | undefined
        for (const source of sources) {
          if (!current()) { return false }
          try {
            const type = await MessagePlatform.selectedMediaType(context, source)
            if (!current()) { return false }
            let sent: boolean
            if (type === photoAccessHelper.PhotoType.VIDEO) { sent = await MessagePlatform.sendVideo(context, state, session, source, current) }
            else if (type === photoAccessHelper.PhotoType.IMAGE) { sent = await MessagePlatform.sendImage(context, state, session, source, current) }
            else { throw new Error('Unsupported selected media type') }
            if (!current()) { return false }
            if (!sent && !failure) { failure = new Error('Media message send failed') }
          } catch (error) { if (!failure) { failure = error as Error } }
        }
        if (failure) { throw failure }
        return true
      },
      captureMedia: async (session: ChatSession): Promise<boolean> => {
        const result = await cameraPicker.pick(context as common.UIAbilityContext,
          [cameraPicker.PickerMediaType.PHOTO, cameraPicker.PickerMediaType.VIDEO],
          { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK })
        if (result.resultCode !== 0 || !result.resultUri) { return false }
        if (result.mediaType === cameraPicker.PickerMediaType.VIDEO) {
          return MessagePlatform.sendVideo(context, state, session, result.resultUri)
        }
        if (result.mediaType === cameraPicker.PickerMediaType.PHOTO) {
          return MessagePlatform.sendImage(context, state, session, result.resultUri)
        }
        throw new Error('Unsupported captured media type')
      },
      chooseImage: async (session: ChatSession): Promise<boolean> => {
        const source = await MessagePlatform.pickMedia(photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE)
        return source ? MessagePlatform.sendImage(context, state, session, source) : false
      },
      chooseVideo: async (session: ChatSession): Promise<boolean> => {
        const source = await MessagePlatform.pickMedia(photoAccessHelper.PhotoViewMIMETypes.VIDEO_TYPE)
        return source ? MessagePlatform.sendVideo(context, state, session, source) : false
      },
      takePhoto: async (session: ChatSession): Promise<boolean> => {
        const source = await MessagePlatform.takePhoto(context as common.UIAbilityContext)
        return source ? MessagePlatform.sendImage(context, state, session, source) : false
      },
      takeVideo: async (session: ChatSession): Promise<boolean> => {
        const source = await MessagePlatform.takeVideo(context as common.UIAbilityContext)
        return source ? MessagePlatform.sendVideo(context, state, session, source) : false
      },
      chooseFile: async (session: ChatSession): Promise<boolean> => {
        const reply = session.reply
        const options = new picker.DocumentSelectOptions()
        options.maxSelectNumber = 1
        const uris = await new picker.DocumentViewPicker(context).select(options)
        if (uris.length === 0) { return false }
        const file = await MessagePlatform.copyToCache(context, uris[0], 'bin')
        const message = await ChatCore.sdk.messageCreator.createFileMessage(file.path, file.name)
        return MessagePlatform.sendWithReply(state, session, message, reply)
      },
      chooseLocation: async (session: ChatSession): Promise<boolean> => {
        const reply = session.reply
        if (!await MessagePlatform.requestLocation(context)) { return false }
        const data = await sceneMap.chooseLocation(context as common.UIAbilityContext,
          { searchEnabled: true, showNearbyPoi: true })
        const message = ChatCore.sdk.messageCreator.createLocationMessage(data.location.latitude,
          data.location.longitude, data.address)
        message.text = data.name ?? ''
        return MessagePlatform.sendWithReply(state, session, message, reply)
      },
      startRecording: async (session: ChatSession): Promise<boolean> => MessagePlatform.startRecording(context, session),
      finishRecording: async (session: ChatSession, cancel: boolean): Promise<boolean> =>
        MessagePlatform.finishRecording(context, state, session, cancel),
      playAudio: async (model: MessageModel): Promise<void> => MessagePlatform.playAudio(context, model),
      stopAudio: async (): Promise<void> => MessagePlatform.stopAudio(),
      requestWaveform: (model: MessageModel): (() => void) => VoiceWaveform.request(context, model,
        async (): Promise<string> => MessagePlatform.ensureLocalMedia(context, model)),
      openFile: async (model: MessageModel): Promise<void> => MessagePlatform.openFile(context, model),
      shareFile: async (model: MessageModel): Promise<void> => MessagePlatform.shareFile(context as common.UIAbilityContext, model),
      ensureLocalMedia: async (model: MessageModel): Promise<string> => MessagePlatform.ensureLocalMedia(context, model),
      openLocation: async (model: MessageModel): Promise<void> => MessagePlatform.openLocation(context, model),
      openLink: async (url: string): Promise<void> => MessagePlatform.openLink(context, url),
      saveMedia: async (model: MessageModel): Promise<boolean> => MessagePlatform.saveMedia(context, model),
      dispose: async (): Promise<void> => MessagePlatform.dispose()
    }
  }

  /** 状态层在预览前调用，避免把失效路径或 HTTP URL 当作本地文件使用。 */
  static async ensureLocalMedia(context: common.Context, model: MessageModel): Promise<string> {
    const attachment = model.file
    const candidates = [model.localMediaUri, attachment?.path ?? '']
    for (const path of candidates) {
      if (path && !isRemoteMediaSource(path) && await MessagePlatform.validFile(path, attachment)) {
        model.localMediaUri = path
        return path
      }
    }
    const source = attachment?.url || model.mediaUri
    if (!source) { throw new Error('Media resource unavailable') }
    const epoch = MessagePlatform.lifetime
    let path: string
    if (isRemoteMediaSource(source)) {
      const key = `${context.cacheDir}:${source}:${attachment?.md5 ?? ''}`
      let pending = MessagePlatform.downloads.get(key)
      if (!pending) {
        pending = MessagePlatform.downloadAttachment(context, model)
        MessagePlatform.downloads.set(key, pending)
        pending.finally(() => { if (MessagePlatform.downloads.get(key) === pending) { MessagePlatform.downloads.delete(key) } }).catch(() => {})
      }
      path = await pending
    } else {
      const file = await MessagePlatform.copyToCache(context, source, attachment?.ext || 'bin')
      path = file.path
    }
    if (epoch !== MessagePlatform.lifetime) { throw new Error('Media operation cancelled') }
    model.localMediaUri = path
    model.transferProgress = 100
    return path
  }

  private static async downloadAttachment(context: common.Context, model: MessageModel): Promise<string> {
    const attachment = model.message.attachment
    if (!attachment || !ChatCore.sdk.storageService) { throw new Error('Attachment download unavailable') }
    const target = MessagePlatform.cachePath(context, model.file?.ext || (model.message.messageType === 3 ? 'mp4' : 'bin'))
    try {
      const path = await ChatCore.sdk.storageService!.downloadAttachment({ attachment, type: 0, saveAs: target },
        (progress: number): void => { model.transferProgress = Math.max(0, Math.min(100, progress)) })
      if (!path || !await MessagePlatform.validFile(path, model.file)) { throw new Error('Attachment content invalid') }
      return path
    } catch (error) {
      await MessagePlatform.removeFile(target)
      model.transferProgress = 0
      throw error as Error
    }
  }

  private static async validFile(path: string, attachment?: V2NIMMessageFileAttachment): Promise<boolean> {
    try {
      const size = fs.statSync(path).size
      if (size <= 0 || (attachment?.size ?? 0) > 0 && size !== attachment?.size) { return false }
      if (attachment?.md5 && /^[a-f0-9]{32}$/i.test(attachment.md5)) {
        return (await Hash.hash(path, 'md5')).toLowerCase() === attachment.md5.toLowerCase()
      }
      return true
    } catch (error) { return false }
  }

  /** action menu 可直接调用的拍照 / 录像入口；返回复制后的沙箱路径。 */
  static async takePhoto(context: common.UIAbilityContext): Promise<string | undefined> {
    return MessagePlatform.takeCamera(context, cameraPicker.PickerMediaType.PHOTO, 'jpg')
  }

  static async takeVideo(context: common.UIAbilityContext): Promise<string | undefined> {
    return MessagePlatform.takeCamera(context, cameraPicker.PickerMediaType.VIDEO, 'mp4')
  }

  private static async takeCamera(context: common.UIAbilityContext, type: cameraPicker.PickerMediaType,
    extension: string): Promise<string | undefined> {
    // CameraPicker 由系统相机处理授权，不为普通相册选择申请全量媒体读取权限。
    const result = await cameraPicker.pick(context, [type], { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK })
    if (result.resultCode !== 0 || !result.resultUri) { return undefined }
    return (await MessagePlatform.copyToCache(context, result.resultUri, extension)).path
  }

  /** 图片/视频/文件/位置共用：带引用发送，成功后只清除本次那把草稿引用。 */
  private static async sendWithReply(state: MessageState, session: ChatSession, message: V2NIMMessage,
    reply: MessageModel | undefined): Promise<boolean> {
    const success = await state.sendPrepared(session, message, reply?.message)
    if (success && session.reply === reply) { session.reply = undefined }
    return success
  }

  private static async sendImage(context: common.Context, state: MessageState,
    session: ChatSession, source: string, current: () => boolean = () => true): Promise<boolean> {
    const reply = session.reply
    const file = await MessagePlatform.copyToCache(context, source, 'jpg')
    let imageSource: image.ImageSource | undefined
    try {
      imageSource = image.createImageSource(file.path)
      const info = await imageSource.getImageInfo()
      if (!current()) { await MessagePlatform.removeFile(file.path); return false }
      const message = await ChatCore.sdk.messageCreator.createImageMessage(file.path, file.name, undefined,
        info.size.width, info.size.height)
      if (!current()) { await MessagePlatform.removeFile(file.path); return false }
      return await MessagePlatform.sendWithReply(state, session, message, reply)
    } catch (error) { await MessagePlatform.removeFile(file.path); throw error as Error }
    finally { if (imageSource) { try { await imageSource.release() } catch (error) {} } }
  }

  private static async sendVideo(context: common.Context, state: MessageState,
    session: ChatSession, source: string, current: () => boolean = () => true): Promise<boolean> {
    const reply = session.reply
    const file = await MessagePlatform.copyToCache(context, source, 'mp4')
    try {
      const info = await MessagePlatform.mediaInfo(file.path)
      if (!current()) { await MessagePlatform.removeFile(file.path); return false }
      const message = await ChatCore.sdk.messageCreator.createVideoMessage(file.path, file.name, undefined,
        info.duration, info.width, info.height)
      if (!current()) { await MessagePlatform.removeFile(file.path); return false }
      return await MessagePlatform.sendWithReply(state, session, message, reply)
    } catch (error) { await MessagePlatform.removeFile(file.path); throw error as Error }
  }

  /** 只查询系统选择器授权的单个URI，不申请全量相册读取权限，也不以文件名猜媒体类型。 */
  private static async selectedMediaType(context: common.Context, source: string): Promise<photoAccessHelper.PhotoType> {
    const helper = photoAccessHelper.getPhotoAccessHelper(context)
    let result: photoAccessHelper.FetchResult<photoAccessHelper.PhotoAsset> | undefined
    try {
      const predicates = new dataSharePredicates.DataSharePredicates()
      predicates.equalTo(photoAccessHelper.PhotoKeys.URI, source)
      result = await helper.getAssets({ fetchColumns: [photoAccessHelper.PhotoKeys.PHOTO_TYPE], predicates })
      return (await result.getFirstObject()).photoType
    } finally {
      try { result?.close() } catch (error) {}
      try { await helper.release() } catch (error) {}
    }
  }

  private static async pickMedia(type: photoAccessHelper.PhotoViewMIMETypes): Promise<string | undefined> {
    return (await MessagePlatform.pickMediaSelection(type, 1))[0]
  }

  private static async pickMediaSelection(type: photoAccessHelper.PhotoViewMIMETypes, limit: number): Promise<string[]> {
    const options = new photoAccessHelper.PhotoSelectOptions()
    options.MIMEType = type
    options.maxSelectNumber = limit
    const result = await new photoAccessHelper.PhotoViewPicker().select(options)
    return Array.from(new Set<string>(result.photoUris.filter((uri: string): boolean => uri.length > 0))).slice(0, limit)
  }

  private static cachePath(context: common.Context, extension: string): string {
    return `${context.cacheDir}/novachat_media_${Date.now()}_${Math.floor(Math.random() * 1000000)}.${mediaExtension('file.' + extension, 'bin')}`
  }

  private static async copyToCache(context: common.Context, source: string, fallback: string): Promise<LocalFile> {
    // fs.open 支持 picker 授权 URI；不可剥掉 file:// 的 authority 再当作路径。
    const file = await fs.open(source, fs.OpenMode.READ_ONLY)
    let target = ''
    try {
      const name = file.name || source.substring(source.lastIndexOf('/') + 1).split(/[?#]/, 1)[0]
      const extension = mediaExtension(name, mediaExtension(source, fallback))
      if (source.startsWith(context.cacheDir + '/') && fs.statSync(source).size > 0) { return { path: source, name } }
      target = MessagePlatform.cachePath(context, extension)
      await fs.copyFile(file.fd, target)
      return { path: target, name }
    } catch (error) { if (target) { await MessagePlatform.removeFile(target) }; throw error as Error }
    finally { try { await fs.close(file) } catch (error) {} }
  }

  private static async mediaInfo(path: string): Promise<MediaInfo> {
    let file: fs.File | undefined
    let extractor: media.AVMetadataExtractor | undefined
    try {
      file = await fs.open(path, fs.OpenMode.READ_ONLY)
      extractor = await media.createAVMetadataExtractor()
      extractor.fdSrc = { fd: file.fd, offset: 0, length: fs.statSync(path).size }
      const metadata = await extractor.fetchMetadata()
      const rotation = Number(metadata.videoOrientation ?? '0')
      let width = Number(metadata.videoWidth ?? '0')
      let height = Number(metadata.videoHeight ?? '0')
      if (rotation === 90 || rotation === 270) { const previous = width; width = height; height = previous }
      return { duration: MessagePlatform.positiveNumber(metadata.duration), width: Number.isFinite(width) ? width : 0,
        height: Number.isFinite(height) ? height : 0 }
    } finally {
      if (extractor) { try { await extractor.release() } catch (error) {} }
      if (file) { try { await fs.close(file) } catch (error) {} }
    }
  }

  private static positiveNumber(value?: string): number {
    const number = Number(value ?? '0')
    return Number.isFinite(number) && number > 0 ? Math.round(number) : 0
  }

  private static async requestPermissions(context: common.Context, permissions: Permissions[]): Promise<boolean> {
    try {
      const result = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, permissions)
      return result.authResults.length === permissions.length && result.authResults.every((value: number): boolean => value === 0)
    } catch (error) { return false }
  }

  private static async requestLocation(context: common.Context): Promise<boolean> {
    const permissions: Permissions[] = ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION']
    try {
      const result = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, permissions)
      // MapKit 支持近似位置，用户只授予模糊定位仍可选择或查看地点。
      return result.authResults.some((value: number): boolean => value === 0)
    } catch (error) { return false }
  }

  private static async startRecording(context: common.Context, session: ChatSession): Promise<boolean> {
    if (MessagePlatform.recorder || MessagePlatform.recordStartPromise || MessagePlatform.recordFinishing) { return false }
    MessagePlatform.recordingCancelled = false
    MessagePlatform.recordSession = session
    MessagePlatform.recordStartPromise = MessagePlatform.startRecordingProcess(context, session)
    try { return await MessagePlatform.recordStartPromise }
    finally { MessagePlatform.recordStartPromise = undefined; if (!MessagePlatform.recorder) { await VoiceWaveform.block('recording', false) } }
  }

  private static async startRecordingProcess(context: common.Context, session: ChatSession): Promise<boolean> {
    try {
      await VoiceWaveform.block('recording', true)
      if (MessagePlatform.recordingCancelled) { return false }
      if (!await MessagePlatform.requestPermissions(context, ['ohos.permission.MICROPHONE'])) { return false }
      if (MessagePlatform.recordingCancelled) { return false }
      MessagePlatform.recordPath = MessagePlatform.cachePath(context, 'm4a')
      MessagePlatform.recorder = await media.createAVRecorder()
      const recorder = MessagePlatform.recorder
      recorder.on('error', (): void => {
        MessagePlatform.recordingCancelled = true
        session.actionFailed = true
        if (!MessagePlatform.recordStartPromise && !MessagePlatform.recordFinishing) {
          MessagePlatform.cleanupRecording(true).catch(() => {})
        }
      })
      const file = await fs.open(MessagePlatform.recordPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC)
      MessagePlatform.recordFd = file.fd
      const profile: media.AVRecorderProfile = { audioBitrate: 64000, audioChannels: 1,
        audioCodec: media.CodecMimeType.AUDIO_AAC, audioSampleRate: 48000,
        fileFormat: media.ContainerFormatType.CFT_MPEG_4A }
      await recorder.prepare({ audioSourceType: media.AudioSourceType.AUDIO_SOURCE_TYPE_MIC,
        profile, url: 'fd://' + file.fd })
      if (MessagePlatform.recordingCancelled) { await MessagePlatform.cleanupRecording(true); return false }
      await recorder.start()
      if (MessagePlatform.recordingCancelled) { await MessagePlatform.cleanupRecording(true); return false }
      MessagePlatform.recordStartAt = Date.now()
      session.recordingSeconds = 0
      session.recordingLevel = 0
      session.recordingWaveform = new Array<number>(32).fill(0)
      MessagePlatform.recordPeaks = []
      let amplitudePending = false
      MessagePlatform.recordTimer = setInterval((): void => {
        if (MessagePlatform.recorder !== recorder || MessagePlatform.recordSession !== session) { return }
        session.recordingSeconds = elapsedSeconds(MessagePlatform.recordStartAt, Date.now())
        if (amplitudePending) { return }
        amplitudePending = true
        recorder.getAudioCapturerMaxAmplitude().then((amplitude: number): void => {
          if (MessagePlatform.recorder === recorder && MessagePlatform.recordSession === session && !MessagePlatform.recordingCancelled) {
            session.recordingLevel = normalizedRecordingLevel(amplitude)
            const sample = Number.isFinite(amplitude) ? Math.max(0, Math.min(32767, amplitude)) / 32767 : 0
            session.recordingWaveform = session.recordingWaveform.slice(-31).concat([sample])
            if (MessagePlatform.recordPeaks.length < 1600) { MessagePlatform.recordPeaks.push(sample) }
          }
        }).catch((): void => {
          if (MessagePlatform.recorder === recorder && MessagePlatform.recordSession === session) { session.recordingLevel = 0 }
        }).finally((): void => { amplitudePending = false })
      }, 80)
      return true
    } catch (error) { await MessagePlatform.cleanupRecording(true); return false }
  }

  private static async finishRecording(context: common.Context, state: MessageState, session: ChatSession, cancel: boolean): Promise<boolean> {
    if (MessagePlatform.recordSession && MessagePlatform.recordSession !== session) { return false }
    if (cancel) { MessagePlatform.recordingCancelled = true }
    if (MessagePlatform.recordStartPromise) { await MessagePlatform.recordStartPromise.catch(() => {}) }
    if (MessagePlatform.recordFinishing) { return false }
    const path = MessagePlatform.recordPath
    if (!MessagePlatform.recorder || !path) { return cancel }
    MessagePlatform.recordFinishing = true
    const reply = session.reply
    const peaks = MessagePlatform.recordPeaks.slice()
    const elapsedMs = Math.max(0, Date.now() - MessagePlatform.recordStartAt)
    try {
      const stopped = await MessagePlatform.cleanupRecording(cancel)
      if (cancel) { return true }
      if (!stopped) { await MessagePlatform.removeFile(path); return false }
      let duration = Math.round(elapsedMs)
      try { const info = await MessagePlatform.mediaInfo(path); if (info.duration > 0) { duration = info.duration } } catch (error) {}
      if (duration <= 0 || fs.statSync(path).size <= 0) { await MessagePlatform.removeFile(path); return false }
      await VoiceWaveform.remember(context, path, duration, peaks).catch(() => {})
      const message = await ChatCore.sdk.messageCreator.createAudioMessage(path, undefined, undefined, duration)
      return await MessagePlatform.sendWithReply(state, session, message, reply)
    } catch (error) { await MessagePlatform.removeFile(path); return false }
    finally { MessagePlatform.recordFinishing = false }
  }

  /** stop/reset 失败也必须执行 release，再关闭 fd。 */
  private static async cleanupRecording(remove: boolean): Promise<boolean> {
    const recorder = MessagePlatform.recorder
    const path = MessagePlatform.recordPath
    const fd = MessagePlatform.recordFd
    MessagePlatform.recorder = undefined; MessagePlatform.recordPath = ''; MessagePlatform.recordFd = -1
    if (MessagePlatform.recordTimer !== undefined) { clearInterval(MessagePlatform.recordTimer); MessagePlatform.recordTimer = undefined }
    const session = MessagePlatform.recordSession
    MessagePlatform.recordSession = undefined
    if (session) { session.recording = false; session.recordingHeld = false; session.recordingSeconds = 0; session.recordingLevel = 0; session.recordingWaveform = []; session.recordingCancel = false }
    let stopped = true
    if (recorder) {
      try { if (recorder.state === 'started' || recorder.state === 'paused') { await recorder.stop() } } catch (error) { stopped = false }
      try { await recorder.reset() } catch (error) { stopped = false }
      try { await recorder.release() } catch (error) { stopped = false }
    }
    if (fd >= 0) { try { await fs.close(fd) } catch (error) {} }
    if (remove && path) { await MessagePlatform.removeFile(path) }
    MessagePlatform.recordPeaks = []
    await VoiceWaveform.block('recording', false)
    return stopped
  }

  static async stopAudio(): Promise<void> {
    MessagePlatform.playerSerial++
    const player = MessagePlatform.player
    const fd = MessagePlatform.playerFd
    MessagePlatform.player = undefined; MessagePlatform.playerFd = -1
    if (MessagePlatform.playingModel) {
      MessagePlatform.playingModel.playing = false
      MessagePlatform.playingModel.audioPositionMs = 0
      MessagePlatform.playingModel.audioDurationMs = 0
      MessagePlatform.playingModel = undefined
    }
    if (MessagePlatform.playerTimer !== undefined) { clearTimeout(MessagePlatform.playerTimer); MessagePlatform.playerTimer = undefined }
    MessagePlatform.playerReady?.(); MessagePlatform.playerReady = undefined
    if (player) { try { await player.release() } catch (error) {} }
    if (fd >= 0) { try { await fs.close(fd) } catch (error) {} }
    await VoiceWaveform.block('playback', false)
  }

  private static async playAudio(context: common.Context, model: MessageModel): Promise<void> {
    if (MessagePlatform.playingModel?.message.messageClientId === model.message.messageClientId) {
      await MessagePlatform.stopAudio(); return
    }
    const stopping = MessagePlatform.stopAudio()
    const serial = MessagePlatform.playerSerial
    await stopping
    if (serial !== MessagePlatform.playerSerial) { return }
    await VoiceWaveform.block('playback', true)
    if (serial !== MessagePlatform.playerSerial) { return }
    MessagePlatform.playingModel = model
    try {
      const path = await MessagePlatform.ensureLocalMedia(context, model)
      if (serial !== MessagePlatform.playerSerial) { return }
      const player = await media.createAVPlayer()
      if (serial !== MessagePlatform.playerSerial) { await player.release().catch(() => {}); return }
      MessagePlatform.player = player
      const file = await fs.open(path, fs.OpenMode.READ_ONLY)
      if (serial !== MessagePlatform.playerSerial) { await fs.close(file).catch(() => {}); return }
      MessagePlatform.playerFd = file.fd
      await new Promise<void>((resolve, reject): void => {
        MessagePlatform.playerReady = resolve
        const fail = (error: Error): void => {
          if (serial !== MessagePlatform.playerSerial) { return }
          reject(error); MessagePlatform.stopAudio().catch(() => {})
        }
        MessagePlatform.playerTimer = setTimeout((): void => { fail(new Error('Audio playback timed out')) }, 15000)
        player.on('stateChange', (next: string): void => {
          if (serial !== MessagePlatform.playerSerial) { return }
          if (next === 'initialized') { player.prepare().catch((error: Error): void => { fail(error) }) }
          else if (next === 'prepared') { player.play().catch((error: Error): void => { fail(error) }) }
          else if (next === 'playing') {
            model.playing = true
            if (MessagePlatform.playerTimer !== undefined) { clearTimeout(MessagePlatform.playerTimer); MessagePlatform.playerTimer = undefined }
            MessagePlatform.playerReady = undefined; resolve()
          } else if (next === 'completed' || next === 'stopped' || next === 'error') { MessagePlatform.stopAudio().catch(() => {}) }
        })
        player.on('timeUpdate', (position: number): void => {
          if (serial !== MessagePlatform.playerSerial || !Number.isFinite(position)) { return }
          model.audioPositionMs = Math.max(0, model.audioDurationMs > 0 ? Math.min(position, model.audioDurationMs) : position)
        })
        player.on('durationUpdate', (duration: number): void => {
          if (serial !== MessagePlatform.playerSerial || !Number.isFinite(duration) || duration <= 0) { return }
          model.audioDurationMs = duration
        })
        player.on('error', (error: Error): void => { fail(error) })
        player.fdSrc = { fd: file.fd, offset: 0, length: fs.statSync(path).size }
      })
    } catch (error) { if (serial === MessagePlatform.playerSerial) { await MessagePlatform.stopAudio() }; throw error as Error }
  }

  static setForeground(foreground: boolean): void { VoiceWaveform.block('background', !foreground).catch(() => {}) }

  /** 页面离开、后台或宿主注销时调用，失效在途播放并取消尚未授权完成的录音。 */
  static async dispose(): Promise<void> {
    MessagePlatform.lifetime++
    VoiceWaveform.clear()
    MessagePlatform.recordingCancelled = true
    await MessagePlatform.stopAudio()
    if (MessagePlatform.recordStartPromise) { await MessagePlatform.recordStartPromise.catch(() => {}) }
    await MessagePlatform.cleanupRecording(true)
  }

  private static async openFile(context: common.Context, model: MessageModel): Promise<void> {
    const path = await MessagePlatform.ensureLocalMedia(context, model)
    await filePreview.openPreview(context, { title: model.file?.name || path.substring(path.lastIndexOf('/') + 1),
      uri: fileUri.getUriFromPath(path), mimeType: MessagePlatform.mimeType(model.file?.ext || mediaExtension(path, 'bin')) }, { x: 100, y: 100 })
  }

  static async shareFile(context: common.UIAbilityContext, model: MessageModel): Promise<void> {
    const path = await MessagePlatform.ensureLocalMedia(context, model)
    const type = model.message.messageType
    const fallback = type === 3 ? 'mp4' : (type === 1 ? 'jpg' : 'bin')
    let utd: string = uniformTypeDescriptor.UniformDataType.FILE
    try { utd = uniformTypeDescriptor.getUniformDataTypeByMIMEType(MessagePlatform.mimeType(model.file?.ext || mediaExtension(path, fallback))) || utd } catch (error) {}
    const title = model.file?.name || path.substring(path.lastIndexOf('/') + 1)
    const data = new systemShare.SharedData({ utd, uri: fileUri.getUriFromPath(path), title })
    await new systemShare.ShareController(data).show(context, {})
  }

  private static async openLocation(context: common.Context, model: MessageModel): Promise<void> {
    const location = model.location
    if (!location) { throw new Error('Location unavailable') }
    if (!await MessagePlatform.requestLocation(context)) { throw new Error('Location permission denied') }
    await sceneMap.queryLocation(context as common.UIAbilityContext, { location: {
      latitude: location.latitude, longitude: location.longitude }, name: location.address, address: location.address })
  }

  private static async openLink(context: common.Context, url: string): Promise<void> {
    const uri = url.trim()
    if (!/^https?:\/\/[^\s]+$/i.test(uri)) { throw new Error('Unsupported link') }
    await (context as common.UIAbilityContext).openLink(uri, { appLinkingOnly: false })
  }

  private static async saveMedia(context: common.Context, model: MessageModel): Promise<boolean> {
    if (model.message.messageType !== 1 && model.message.messageType !== 3) { return false }
    let helper: photoAccessHelper.PhotoAccessHelper | undefined
    let input: fs.File | undefined
    let output: fs.File | undefined
    let target = ''
    try {
      const path = await MessagePlatform.ensureLocalMedia(context, model)
      const video = model.message.messageType === 3
      helper = photoAccessHelper.getPhotoAccessHelper(context)
      // API 12：系统确认后仅授予目标文件写入权，无需声明或申请整库写权限。
      const targets = await helper.showAssetsCreationDialog([fileUri.getUriFromPath(path)], [{
        fileNameExtension: mediaExtension(path, video ? 'mp4' : 'jpg'),
        photoType: video ? photoAccessHelper.PhotoType.VIDEO : photoAccessHelper.PhotoType.IMAGE
      }])
      if (targets.length !== 1 || !targets[0].startsWith('file://media/')) { return false }
      target = targets[0]
      input = await fs.open(path, fs.OpenMode.READ_ONLY)
      output = await fs.open(target, fs.OpenMode.READ_WRITE)
      await fs.copyFile(input.fd, output.fd)
      return true
    } catch (error) {
      if (target) { await MessagePlatform.removeFile(target) }
      return false
    } finally {
      if (input) { try { await fs.close(input) } catch (error) {} }
      if (output) { try { await fs.close(output) } catch (error) {} }
      if (helper) { try { await helper.release() } catch (error) {} }
    }
  }

  private static async removeFile(path: string): Promise<void> { try { await fs.unlink(path) } catch (error) {} }

  private static mimeType(extension: string): string {
    const ext = extension.toLowerCase().replace(/^\./, '')
    if (ext === 'pdf') { return 'application/pdf' }
    if (ext === 'txt' || ext === 'log') { return 'text/plain' }
    if (ext === 'doc') { return 'application/msword' }
    if (ext === 'docx') { return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' }
    if (ext === 'xls') { return 'application/vnd.ms-excel' }
    if (ext === 'xlsx') { return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }
    if (ext === 'ppt') { return 'application/vnd.ms-powerpoint' }
    if (ext === 'pptx') { return 'application/vnd.openxmlformats-officedocument.presentationml.presentation' }
    if (ext === 'zip') { return 'application/zip' }
    if (ext === 'jpg' || ext === 'jpeg') { return 'image/jpeg' }
    if (ext === 'png') { return 'image/png' }
    if (ext === 'gif') { return 'image/gif' }
    if (ext === 'webp') { return 'image/webp' }
    if (ext === 'heic' || ext === 'heif') { return 'image/heif' }
    if (ext === 'mp3') { return 'audio/mpeg' }
    if (ext === 'amr') { return 'audio/amr' }
    if (ext === 'm4a' || ext === 'aac') { return 'audio/mp4' }
    if (ext === 'mp4') { return 'video/mp4' }
    if (ext === 'mov') { return 'video/quicktime' }
    return 'application/octet-stream'
  }
}
