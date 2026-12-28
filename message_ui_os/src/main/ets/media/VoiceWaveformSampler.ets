import { media } from '@kit.MediaKit'
import { audio } from '@kit.AudioKit'
import fs from '@ohos.file.fs'
import { voiceSampleWindows, interpolateVoicePeaks } from './VoiceSampleWindows'

export interface VoiceWaveformData { version: number; durationMs: number; samples: number[] }
export class VoiceAnalysisControl {
  cancelled: boolean = false
  onCancel: () => void = () => {}
  cancel(): void { this.cancelled = true; this.onCancel() }
  check(): void { if (this.cancelled) { throw new Error('Waveform analysis cancelled') } }
}
interface WindowAmplitude { duration: number; level: number }

/** 每个窗口使用新的渲染器，防止amplitudeUpdate继承前一窗口的累计最大值。 */
async function sampleWindow(path: string, requestedStart: number, control: VoiceAnalysisControl,
  onPrepared: (duration: number) => void = () => {}): Promise<WindowAmplitude> {
  let player: media.AVPlayer | undefined
  let file: fs.File | undefined
  let timer: number | undefined
  let closed: boolean = false
  try {
    control.check()
    player = await media.createAVPlayer()
    control.check()
    file = await fs.open(path, fs.OpenMode.READ_ONLY)
    control.check()
    const scanner = player
    return await new Promise<WindowAmplitude>((resolve, reject): void => {
      let duration: number = 0
      const fail = (error: Error): void => { if (!closed) { closed = true; reject(error) } }
      const play = (): void => {
        if (!closed && !control.cancelled) { scanner.play().catch(fail) }
      }
      control.onCancel = (): void => fail(new Error('Waveform analysis cancelled'))
      timer = setTimeout((): void => fail(new Error('Amplitude window timed out')), 5000)
      scanner.on('stateChange', (state: string): void => {
        if (closed || control.cancelled) { return }
        if (state === 'initialized') { scanner.prepare().catch(fail) }
        else if (state === 'prepared') {
          duration = scanner.duration
          if (!Number.isFinite(duration) || duration <= 0 || duration > 120000) { fail(new Error('Invalid audio duration')); return }
          onPrepared(duration)
          try {
            scanner.setVolume(0)
            scanner.audioEffectMode = audio.AudioEffectMode.EFFECT_NONE
            const start = requestedStart < 0 ? voiceSampleWindows(duration)[0] : requestedStart
            if (start > 0) { scanner.seek(start, media.SeekMode.SEEK_CLOSEST) } else { play() }
          } catch (error) { fail(error as Error) }
        } else if (state === 'completed') { fail(new Error('Amplitude window ended without samples')) }
        else if (state === 'error') { fail(new Error('Amplitude window failed')) }
      })
      scanner.on('seekDone', (): void => play())
      scanner.on('amplitudeUpdate', (values: number[]): void => {
        if (closed || control.cancelled || values.length === 0) { return }
        let peak = 0
        for (const value of values) { if (Number.isFinite(value)) { peak = Math.max(peak, Math.max(0, Math.min(1, value))) } }
        closed = true; resolve({ duration, level: peak })
      })
      scanner.on('audioInterrupt', (event: audio.InterruptEvent): void => {
        if (event.hintType !== audio.InterruptHint.INTERRUPT_HINT_NONE) { fail(new Error('Amplitude window interrupted')) }
      })
      scanner.on('error', (error: Error): void => fail(error))
      scanner.fdSrc = { fd: file!.fd, offset: 0, length: fs.statSync(path).size }
    })
  } finally {
    closed = true; control.onCancel = () => {}
    if (timer !== undefined) { clearTimeout(timer) }
    if (player) { try { await player.release() } catch (_) {} }
    if (file) { try { await fs.close(file) } catch (_) {} }
  }
}

export async function sampleVoiceWaveform(path: string, control: VoiceAnalysisControl,
  onSamples: (samples: number[]) => void): Promise<VoiceWaveformData> {
  const session = audio.getAudioManager().getSessionManager()
  let mixed: boolean = false
  try {
    control.check()
    if (!session.isAudioSessionActivated()) {
      await session.activateAudioSession({ concurrencyMode: audio.AudioConcurrencyMode.CONCURRENCY_MIX_WITH_OTHERS }); mixed = true
    }
    const children: Set<VoiceAnalysisControl> = new Set<VoiceAnalysisControl>()
    control.onCancel = (): void => children.forEach((child: VoiceAnalysisControl): void => child.cancel())
    const captured: Map<number, number> = new Map<number, number>()
    let prepared: (duration: number) => void = () => {}
    let prepareFailed: (error: Error) => void = () => {}
    const preparation = new Promise<number>((resolve, reject): void => { prepared = resolve; prepareFailed = reject })
    let failure: Error | undefined
    const fail = (error: Error): void => {
      if (!failure) { failure = error }
      children.forEach((item: VoiceAnalysisControl): void => item.cancel())
    }
    const firstControl = new VoiceAnalysisControl()
    children.add(firstControl)
    // prepare已给出真实文件时长；不必等首窗约500ms的振幅回调才启动其他窗口。
    const firstWork = sampleWindow(path, -1, firstControl, prepared).then((first: WindowAmplitude): void => {
      if (!control.cancelled) { captured.set(voiceSampleWindows(first.duration)[0], first.level) }
    }).catch((error: Error): void => { prepareFailed(error); fail(error) })
      .finally((): void => { children.delete(firstControl) })
    let duration: number
    try { duration = await preparation; control.check() }
    catch (error) { await firstWork; throw error as Error }
    const positions = voiceSampleWindows(duration)
    const pending = Array.from(new Set<number>(positions)).filter((position: number): boolean => position !== positions[0])
    let cursor = 0
    const worker = async (): Promise<void> => {
      while (cursor < pending.length && !failure && !control.cancelled) {
        const start = pending[cursor++]
        const child = new VoiceAnalysisControl()
        children.add(child)
        try {
          const result = await sampleWindow(path, start, child)
          if (!control.cancelled) { captured.set(start, result.level) }
        } catch (error) {
          fail(error as Error)
        } finally { children.delete(child) }
      }
    }
    // 首窗占用一个并发位，完成并释放后继续取队列，始终最多4个播放器。
    const workers: Promise<void>[] = [firstWork.then(worker)]
    for (let i = 0; i < Math.min(3, pending.length); i++) { workers.push(worker()) }
    await Promise.all(workers)
    control.check()
    if (failure) { throw failure }
    const samples = interpolateVoicePeaks(positions.map((position: number): number => captured.get(position) ?? 0))
    onSamples(samples)
    return { version: 3, durationMs: duration, samples }
  } finally {
    control.onCancel = () => {}
    if (mixed) { try { await session.deactivateAudioSession() } catch (_) {} }
  }
}
