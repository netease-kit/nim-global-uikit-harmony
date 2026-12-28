/** 页面只声明视觉表面，窗口与系统栏仍由Sample统一绘制。 */
export enum OsWindowSurfaceKind {
  Plain = 'plain',
  Profile = 'profile',
  Media = 'media',
  MediaEditor = 'media_editor'
}

@ObservedV2
export class OsWindowSurface {
  static readonly SETTINGS_BACKGROUND_HEIGHT: number = 364
  private static instance?: OsWindowSurface
  private static serial: number = 0
  static get shared(): OsWindowSurface {
    if (!OsWindowSurface.instance) { OsWindowSurface.instance = new OsWindowSurface() }
    return OsWindowSurface.instance
  }
  static allocate(): number { return ++OsWindowSurface.serial }
  @Trace kind: OsWindowSurfaceKind = OsWindowSurfaceKind.Plain
  @Trace baseColor: Resource = $r('app.color.os_background')
  @Trace bottomColor: Resource = $r('app.color.os_background')
  @Trace topInset: number = 0
  @Trace bottomInset: number = 0
  @Trace scrollingProfile: boolean = false
  @Trace profileScrollOffset: number = 0
  @Trace modalMask: Resource | undefined = undefined
  private owner: number = 0
  static normalizeProfileScroll(offset: number): number {
    return Number.isFinite(offset) ? Math.max(0, Math.min(OsWindowSurface.SETTINGS_BACKGROUND_HEIGHT, offset)) : 0
  }
  show(owner: number, kind: OsWindowSurfaceKind, baseColor: Resource = $r('app.color.os_background'),
    scrollingProfile: boolean = false, scrollOffset: number = 0, bottomColor?: Resource): void {
    if (this.owner !== owner) { this.modalMask = undefined }
    this.owner = owner; this.kind = kind; this.baseColor = baseColor
    this.bottomColor = bottomColor ?? baseColor
    this.scrollingProfile = scrollingProfile && kind === OsWindowSurfaceKind.Profile
    this.profileScrollOffset = this.scrollingProfile ? OsWindowSurface.normalizeProfileScroll(scrollOffset) : 0
  }
  scrollProfile(owner: number, offset: number): void {
    if (owner !== this.owner || this.kind !== OsWindowSurfaceKind.Profile || !this.scrollingProfile) { return }
    this.profileScrollOffset = OsWindowSurface.normalizeProfileScroll(offset)
  }
  hide(owner: number): void { if (this.owner === owner) { this.reset() } }
  mask(owner: number, mask?: Resource): void { if (this.owner === owner) { this.modalMask = mask } }
  reset(): void { this.owner = 0; this.kind = OsWindowSurfaceKind.Plain; this.baseColor = $r('app.color.os_background'); this.bottomColor = this.baseColor; this.scrollingProfile = false; this.profileScrollOffset = 0; this.modalMask = undefined }
}
