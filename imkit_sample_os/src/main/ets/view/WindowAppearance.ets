import { window, FrameCallback } from '@kit.ArkUI'
import { OsWindowSurface, OsWindowSurfaceKind } from '@nimkit-overseas/chat_core_os'

/** API12：页面恢复后一帧复核，避开外部页面退出时尚未完成的异步窗口恢复。 */
class WindowRestoreFrame extends FrameCallback {
  private restore: () => void
  constructor(restore: () => void) { super(); this.restore = restore }
  onIdle(_timeLeftInNano: number): void { this.restore() }
}

/** 只有Sample装配窗口安全边距；业务页面只绘制材质，不自行偏移系统区域。 */
@ObservedV2
export class WindowAppearance {
  // 与OsUiState一致延迟构造，避免在类装饰器完成前创建不受Trace追踪的实例。
  private static sharedInstance?: WindowAppearance
  static get shared(): WindowAppearance {
    if (!WindowAppearance.sharedInstance) { WindowAppearance.sharedInstance = new WindowAppearance() }
    return WindowAppearance.sharedInstance
  }
  get top(): number { return OsWindowSurface.shared.topInset }
  @Trace bottom: number = 0
  @Trace keyboard: boolean = false
  private static main?: window.Window
  private static visible: boolean = false
  private static modalMask?: Resource
  private static generation: number = 0
  private static onAvoidChanged = (_event: window.AvoidAreaOptions): void => {
    WindowAppearance.measure()
    WindowAppearance.afterFrame()
  }

  static install(main: window.Window): void {
    WindowAppearance.release()
    WindowAppearance.main = main
    WindowAppearance.visible = true
    main.on('avoidAreaChange', WindowAppearance.onAvoidChanged)
    WindowAppearance.restoreLayout()
    WindowAppearance.measure()
    WindowAppearance.apply()
  }

  /** 原生router通话页离开后，由当前可见的宿主重新拥有窗口。 */
  static show(): void {
    WindowAppearance.visible = true
    WindowAppearance.generation++
    WindowAppearance.restoreLayout()
    WindowAppearance.apply()
    WindowAppearance.afterFrame()
  }

  static hide(): void {
    WindowAppearance.visible = false
    WindowAppearance.generation++
  }

  /** 窗口全屏切换不保证发avoidAreaChange；宿主内容重排是第二个真实事件来源。 */
  static contentLayoutChanged(): void { WindowAppearance.afterFrame() }

  private static afterFrame(): void {
    const main = WindowAppearance.main
    const generation = WindowAppearance.generation
    if (!main || !WindowAppearance.visible) { return }
    main.getUIContext().postFrameCallback(new WindowRestoreFrame(() => {
      if (main !== WindowAppearance.main || generation !== WindowAppearance.generation || !WindowAppearance.visible) { return }
      WindowAppearance.restoreLayout()
    }))
  }

  private static restoreLayout(): void {
    const main = WindowAppearance.main
    const generation = WindowAppearance.generation
    if (!main || !WindowAppearance.visible) { return }
    try {
      if (main.getWindowProperties().isLayoutFullScreen) { return }
      main.setWindowLayoutFullScreen(true).then(() => {
        if (main !== WindowAppearance.main || generation !== WindowAppearance.generation || !WindowAppearance.visible) { return }
        WindowAppearance.measure()
        WindowAppearance.apply()
      }).catch(() => console.warn('NovaChat window drawing setup failed'))
    } catch (_) { console.warn('NovaChat window layout restore failed') }
  }

  /** RESIZE由ArkUI改变实际可用高度；窗口未被键盘覆盖时，不依赖不会到达的重叠区域事件。 */
  static updateViewport(height: number): void {
    const main = WindowAppearance.main
    if (!main || height <= 0) { return }
    const fullHeight = main.getUIContext().px2vp(main.getWindowProperties().windowRect.height)
    WindowAppearance.shared.keyboard = fullHeight - height >
      WindowAppearance.shared.top + WindowAppearance.shared.bottom + 1
  }

  /** 原生Sheet遮罩不修改显式系统栏底色，由窗口唯一所有者同步状态栏。 */
  static setModalMask(mask?: Resource): void {
    WindowAppearance.modalMask = mask
    WindowAppearance.apply()
  }

  static apply(): void {
    const main = WindowAppearance.main
    if (!WindowAppearance.visible || !main) { return }
    try {
      const resources = main.getUIContext().getHostContext()?.resourceManager
      if (!resources) { return }
      const background = `#${(resources.getColorSync((OsWindowSurface.shared.baseColor ?? $r('app.color.os_background')).id) >>> 0).toString(16).padStart(8, '0')}`
      const bottom = `#${(resources.getColorSync((OsWindowSurface.shared.bottomColor ?? OsWindowSurface.shared.baseColor ?? $r('app.color.os_background')).id) >>> 0).toString(16).padStart(8, '0')}`
      const content = `#${(resources.getColorSync($r('app.color.os_text_primary').id) >>> 0).toString(16).padStart(8, '0')}`
      main.setWindowBackgroundColor(background)
      const surface = OsWindowSurface.shared.kind
      const media = surface === OsWindowSurfaceKind.Media || surface === OsWindowSurfaceKind.MediaEditor
      let statusBackground = media ? '#FF111111' : background
      const modalMask = WindowAppearance.modalMask ?? OsWindowSurface.shared.modalMask
      if (modalMask) {
        const mask = resources.getColorSync(modalMask.id) >>> 0
        const alpha = (mask >>> 24) / 255
        const base = parseInt(background.slice(1), 16)
        let blended = 0xFF000000
        for (const shift of [16, 8, 0]) {
          blended |= Math.round(((mask >>> shift) & 255) * alpha + ((base >>> shift) & 255) * (1 - alpha)) << shift
        }
        statusBackground = `#${(blended >>> 0).toString(16).padStart(8, '0')}`
      }
      main.setWindowSystemBarProperties({ statusBarColor: statusBackground,
        navigationBarColor: surface === OsWindowSurfaceKind.Media ? '#FF111111' : bottom,
        statusBarContentColor: media ? '#FFFFFFFF' : content, navigationBarContentColor: surface === OsWindowSurfaceKind.Media ? '#FFFFFFFF' : content })
        .catch(() => console.warn('NovaChat system bar appearance failed'))
    } catch (_) { console.warn('NovaChat window appearance failed') }
  }

  private static measure(): void {
    const main = WindowAppearance.main
    if (!main) { return }
    try {
      const system = main.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
      const gesture = main.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR)
      OsWindowSurface.shared.topInset = main.getUIContext().px2vp(system.topRect.height)
      WindowAppearance.shared.bottom = main.getUIContext().px2vp(Math.max(system.bottomRect.height, gesture.bottomRect.height))
      OsWindowSurface.shared.bottomInset = WindowAppearance.shared.bottom
    } catch (_) { console.warn('NovaChat system inset measurement failed') }
  }

  static release(): void {
    WindowAppearance.hide()
    WindowAppearance.modalMask = undefined
    WindowAppearance.main?.off('avoidAreaChange', WindowAppearance.onAvoidChanged)
    WindowAppearance.main = undefined
    OsWindowSurface.shared.topInset = 0
    OsWindowSurface.shared.bottomInset = 0
    WindowAppearance.shared.bottom = 0
    WindowAppearance.shared.keyboard = false
  }
}
