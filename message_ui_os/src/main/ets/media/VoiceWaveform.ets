import { common } from '@kit.AbilityKit'
import { ChatCore } from '@nimkit-overseas/chat_core_os'
import fs from '@ohos.file.fs'
import Hash from '@ohos.file.hash'
import { MessageModel } from '../model/MessageModel'
import { VoiceAnalysisControl, VoiceWaveformData, sampleVoiceWaveform } from './VoiceWaveformSampler'
import { voiceWaveformBars } from './VoiceWaveformRules'

class WaveformLocation {
  key: string
  directory: string
  file: string
  constructor(key: string, directory: string, file: string) { this.key = key; this.directory = directory; this.file = file }
}
class WaveformJob {
  listeners: Map<number, MessageModel> = new Map<number, MessageModel>()
  control: VoiceAnalysisControl = new VoiceAnalysisControl()
  location: WaveformLocation
  source: string
  generation: number
  constructor(location: WaveformLocation, source: string, generation: number) { this.location = location; this.source = source; this.generation = generation }
}
class CacheFile {
  path: string
  modified: number
  constructor(path: string, modified: number) { this.path = path; this.modified = modified }
}

/** 本机展示缓存；只存64个振幅，不写SDK实体/消息扩展。可见语音串行分析，离屏/后台/用户操作均可取消。 */
export class VoiceWaveform {
  private static generation: number = 0
  private static serial: number = 0
  private static memory: Map<string, VoiceWaveformData> = new Map<string, VoiceWaveformData>()
  private static jobs: Map<string, WaveformJob> = new Map<string, WaveformJob>()
  private static queue: WaveformJob[] = []
  private static working?: WaveformJob
  private static work?: Promise<void>
  private static blocked: Set<string> = new Set<string>()

  static clear(): void {
    VoiceWaveform.generation++
    VoiceWaveform.working?.control.cancel()
    VoiceWaveform.jobs.clear(); VoiceWaveform.queue = []; VoiceWaveform.memory.clear()
  }
  static async block(owner: string, blocked: boolean): Promise<void> {
    if (blocked) {
      VoiceWaveform.blocked.add(owner)
      VoiceWaveform.working?.control.cancel()
      await VoiceWaveform.work?.catch(() => {})
    } else { VoiceWaveform.blocked.delete(owner); VoiceWaveform.drain() }
  }
  private static valid(data: VoiceWaveformData): boolean {
    return data?.version === 3 && Number.isFinite(data.durationMs) && data.durationMs > 0 && data.durationMs <= 120000 &&
      Array.isArray(data.samples) && data.samples.length === 64 && data.samples.every((value: number): boolean => Number.isFinite(value) && value >= 0 && value <= 1)
  }
  private static keep(key: string, data: VoiceWaveformData): void {
    VoiceWaveform.memory.delete(key); VoiceWaveform.memory.set(key, data)
    while (VoiceWaveform.memory.size > 256) {
      const oldest: string | undefined = VoiceWaveform.memory.keys().next().value as string | undefined
      if (oldest !== undefined) { VoiceWaveform.memory.delete(oldest) }
    }
  }
  private static async location(context: common.Context, path: string, account: string): Promise<WaveformLocation> {
    const digest = await Hash.hash(path, 'md5')
    if (!/^[a-fA-F0-9]{32}$/.test(digest)) { throw new Error('Invalid audio fingerprint') }
    const directory = `${context.cacheDir}/os-voice-waveforms-v3-${encodeURIComponent(account)}`
    const key = `${account}:${digest}:${fs.statSync(path).size}`
    return new WaveformLocation(key, directory, `${directory}/${digest}.json`)
  }
  private static async read(location: WaveformLocation): Promise<VoiceWaveformData | undefined> {
    const existing = VoiceWaveform.memory.get(location.key)
    if (existing) { VoiceWaveform.keep(location.key, existing); return existing }
    const epoch = VoiceWaveform.generation
    try {
      const stat = await fs.stat(location.file)
      if (stat.size <= 0 || stat.size > 16384) { return undefined }
      const data = JSON.parse(await fs.readText(location.file)) as VoiceWaveformData
      if (epoch === VoiceWaveform.generation && VoiceWaveform.valid(data)) { VoiceWaveform.keep(location.key, data); return data }
    } catch (_) {}
    return undefined
  }
  private static async write(location: WaveformLocation, data: VoiceWaveformData, current: () => boolean): Promise<void> {
    if (!current() || !VoiceWaveform.valid(data)) { return }
    const temp = `${location.file}.${++VoiceWaveform.serial}.tmp`
    let file: fs.File | undefined
    try {
      try { await fs.mkdir(location.directory, true) } catch (_) { if (!fs.accessSync(location.directory)) { return } }
      file = await fs.open(temp, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE)
      await fs.write(file.fd, JSON.stringify(data))
      await fs.close(file); file = undefined
      if (!current()) { return }
      await fs.rename(temp, location.file)
      const names = (await fs.listFile(location.directory)).filter((name: string): boolean => name.endsWith('.json'))
      if (names.length > 256) {
        const entries = await Promise.all(names.map(async (name: string): Promise<CacheFile> => {
          const path = `${location.directory}/${name}`
          try { return new CacheFile(path, (await fs.stat(path)).mtime) } catch (_) { return new CacheFile(path, 0) }
        }))
        entries.sort((a: CacheFile, b: CacheFile): number => a.modified - b.modified)
        for (const entry of entries.slice(0, entries.length - 256)) { try { await fs.unlink(entry.path) } catch (_) {} }
      }
    } finally {
      if (file) { try { await fs.close(file) } catch (_) {} }
      try { await fs.unlink(temp) } catch (_) {}
    }
  }
  static request(context: common.Context, model: MessageModel, localFile: () => Promise<string>): () => void {
    let active: boolean = true
    let job: WaveformJob | undefined
    const listener = ++VoiceWaveform.serial
    const epoch = VoiceWaveform.generation
    const account = ChatCore.sdk.loginService.getLoginUser() ?? ''
    const id = model.message.messageClientId
    const current = (): boolean => active && epoch === VoiceWaveform.generation && account.length > 0 &&
      ChatCore.sdk.loginService.getLoginUser() === account && model.message.messageClientId === id
    const load = async (): Promise<void> => {
      if (!current() || model.message.messageType !== 2) { return }
      const source = await localFile()
      if (!current()) { return }
      const location = await VoiceWaveform.location(context, source, account)
      const cached = await VoiceWaveform.read(location)
      if (!current()) { return }
      if (cached) { model.audioWaveform = cached.samples; return }
      job = VoiceWaveform.jobs.get(location.key)
      if (!job) {
        job = new WaveformJob(location, source, epoch)
        VoiceWaveform.jobs.set(location.key, job); VoiceWaveform.queue.push(job)
      }
      job.listeners.set(listener, model)
      VoiceWaveform.drain()
    }
    load().catch(() => {})
    return (): void => {
      active = false
      job?.listeners.delete(listener)
      if (job && job.listeners.size === 0) { job.control.cancel() }
    }
  }
  private static drain(): void {
    if (VoiceWaveform.working || VoiceWaveform.blocked.size > 0) { return }
    const job = VoiceWaveform.queue.shift()
    if (!job) { return }
    if (job.generation !== VoiceWaveform.generation || job.listeners.size === 0) {
      if (VoiceWaveform.jobs.get(job.location.key) === job) { VoiceWaveform.jobs.delete(job.location.key) }
      VoiceWaveform.drain(); return
    }
    // A user playback can interrupt analysis; keep the visible listeners and retry after that activity ends.
    job.control = new VoiceAnalysisControl()
    VoiceWaveform.working = job
    const current = (): boolean => job.generation === VoiceWaveform.generation && !job.control.cancelled && job.listeners.size > 0
    VoiceWaveform.work = sampleVoiceWaveform(job.source, job.control, (_samples: number[]): void => {
      // 完整分析前保留稳定占位，完成时仅一次提交真实柱高，不触碰播放时间。
    }).then(async (data: VoiceWaveformData): Promise<void> => {
      if (!current()) { return }
      VoiceWaveform.keep(job.location.key, data)
      job.listeners.forEach((model: MessageModel): void => { model.audioWaveform = data.samples })
      await VoiceWaveform.write(job.location, data, current)
    }).catch(() => {}).finally((): void => {
      VoiceWaveform.working = undefined
      if (job.generation === VoiceWaveform.generation && job.listeners.size > 0 && job.control.cancelled) {
        VoiceWaveform.queue.unshift(job)
      } else if (VoiceWaveform.jobs.get(job.location.key) === job) { VoiceWaveform.jobs.delete(job.location.key) }
      VoiceWaveform.drain()
    })
  }
  static async remember(context: common.Context, path: string, durationMs: number, peaks: number[]): Promise<void> {
    const epoch = VoiceWaveform.generation
    const account = ChatCore.sdk.loginService.getLoginUser() ?? ''
    if (!account || peaks.length === 0) { return }
    const current = (): boolean => epoch === VoiceWaveform.generation && ChatCore.sdk.loginService.getLoginUser() === account
    const location = await VoiceWaveform.location(context, path, account)
    if (!current()) { return }
    const data: VoiceWaveformData = { version: 3, durationMs, samples: voiceWaveformBars(peaks, 64) }
    if (!VoiceWaveform.valid(data)) { return }
    VoiceWaveform.keep(location.key, data)
    await VoiceWaveform.write(location, data, current)
  }
}
