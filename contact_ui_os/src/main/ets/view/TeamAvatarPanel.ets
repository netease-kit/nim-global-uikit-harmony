import { LengthMetrics, promptAction } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'
import { camera, cameraPicker } from '@kit.CameraKit'
import { OsIcon, OsUiState, ChatCore, OS_TEAM_AVATAR_PRESETS } from '@nimkit-overseas/chat_core_os'
import { pickTeamAvatarPhoto, uploadTeamAvatarUri } from './TeamAvatarUpload'
import { TeamAvatar } from './TeamWidgets'

/** 查看群头像；编辑仅选择五张预设或通过系统相册/相机上传。 */
@ComponentV2
export struct TeamAvatarPanel {
  @Param teamId: string = ''
  @Param name: string = ''
  @Param avatar: string = ''
  @Param editable: boolean = false
  @Param startEditing: boolean = false
  @Event onPickerChange: (picking: boolean) => void = () => {}
  @Event onEditingChange: (editing: boolean) => void = () => {}
  @Event onPreview: (uri: string) => void = () => {}
  @Event onClose: () => void = () => {}
  @Event onSave: (url: string) => Promise<boolean> = async (_url: string) => false
  @Local ui: OsUiState = OsUiState.shared
  @Local editing: boolean = false
  @Local selectedAvatar: string = ''
  @Local busy: boolean = false
  private active: boolean = false
  private currentAccount: string = ''
  private sessionValid: () => boolean = () => false

  @Monitor('editing')
  editingChanged(): void { this.onEditingChange(this.editing) }
  private setEditing(editing: boolean): void {
    this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, () => { this.editing = editing })
  }
  private current(accountId: string): boolean {
    try { return this.active && accountId.length > 0 && this.sessionValid() && accountId === ChatCore.sdk.loginService.getLoginUser() }
    catch (_) { return false }
  }
  private async save(): Promise<void> {
    if (this.busy || !this.editable) { return }
    if (!this.selectedAvatar || this.selectedAvatar === this.avatar) { this.setEditing(false); return }
    const accountId = this.currentAccount
    if (!this.current(accountId)) { return }
    this.busy = true
    try {
      const saved = await this.onSave(this.selectedAvatar)
      if (saved && this.current(accountId)) { this.onPreview(this.selectedAvatar); this.onClose() }
    } catch (_) {
      if (this.current(accountId)) { promptAction.showToast({ message: $r('app.string.os_load_failed') }) }
    } finally { this.busy = false }
  }
  private resetDraft(): void { this.selectedAvatar = this.avatar }
  private async album(): Promise<void> {
    if (this.busy || !this.editable) { return }
    const accountId = this.currentAccount
    const context = this.getUIContext().getHostContext()
    if (!context || !this.current(accountId)) { return }
    this.busy = true
    this.onPickerChange(true)
    try {
      const uri = await pickTeamAvatarPhoto()
      if (!this.current(accountId) || !uri) { return }
      await this.saveUri(uri, context.cacheDir, accountId)
    } catch (_) {
      if (this.current(accountId)) { promptAction.showToast({ message: $r('app.string.os_load_failed') }) }
    } finally { this.onPickerChange(false); this.busy = false }
  }
  private async shoot(): Promise<void> {
    if (this.busy || !this.editable) { return }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined
    const accountId = this.currentAccount
    if (!context || !this.current(accountId)) { return }
    this.busy = true
    this.onPickerChange(true)
    try {
      const result = await cameraPicker.pick(context, [cameraPicker.PickerMediaType.PHOTO], { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK })
      if (result.resultCode !== 0 || !result.resultUri || !this.current(accountId)) { return }
      await this.saveUri(result.resultUri, context.cacheDir, accountId)
    } catch (_) {
      if (this.current(accountId)) { promptAction.showToast({ message: $r('app.string.os_load_failed') }) }
    } finally { this.onPickerChange(false); this.busy = false }
  }
  private async saveUri(uri: string, cacheDir: string, accountId: string): Promise<void> {
    const previous = this.selectedAvatar
    this.selectedAvatar = uri
    this.onPreview(uri)
    try {
      const url = await uploadTeamAvatarUri(uri, cacheDir, accountId, () => this.current(accountId))
      if (!this.current(accountId)) { return }
      const saved = await this.onSave(url)
      if (saved && this.current(accountId)) { this.onClose() }
      else if (this.current(accountId)) { this.selectedAvatar = previous; this.onPreview(previous) }
    } catch (error) {
      if (this.current(accountId)) { this.selectedAvatar = previous; this.onPreview(previous) }
      throw new Error('Avatar upload failed')
    }
  }
  @Builder private cameraMenu() {
    Menu() {
      MenuItem({ startIcon: $r('app.media.os_camera'), content: $r('app.string.os_team_shoot') }).onClick(() => this.shoot())
      MenuItem({ startIcon: $r('app.media.os_team_album'), content: $r('app.string.os_team_album') }).onClick(() => this.album())
    }
  }
  @Builder private editor() {
    Column() {
      Row() {
        Button($r('app.string.os_cancel')).fontSize(16).fontWeight(FontWeight.Regular).fontColor($r('app.color.os_text_primary'))
          .backgroundColor(Color.Transparent).enabled(!this.busy).onClick(() => { this.resetDraft(); this.setEditing(false) })
        Blank()
        Button($r('app.string.os_done')).fontSize(16).fontWeight(FontWeight.Regular).fontColor($r('app.color.os_link'))
          .backgroundColor(Color.Transparent).enabled(!this.busy && this.editable).onClick(() => this.save())
      }.width('100%').height(44).direction(this.ui.direction)
      Scroll() {
        Column({ space: 24 }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            Stack() {
              TeamAvatar({ teamId: this.teamId, name: this.name, avatar: this.selectedAvatar, avatarSize: 136 })
              if (this.busy) { LoadingProgress().width(32).height(32).color($r('app.color.os_link')).hitTestBehavior(HitTestMode.None) }
            }.width(136).height(136)
            Button({ type: ButtonType.Circle }) {
              OsIcon({ source: $r('app.media.os_camera'), iconSize: 24, tint: Color.White })
            }.width(38).height(38).backgroundColor(Color.Black).enabled(!this.busy)
              .bindMenu(this.cameraMenu()).accessibilityText($r('app.string.os_group_avatar'))
          }.width(136).height(136)
          Grid() {
            ForEach(OS_TEAM_AVATAR_PRESETS, (url: string) => {
              GridItem() {
                Button({ type: ButtonType.Circle }) {
                  Stack() {
                    TeamAvatar({ avatar: url, avatarSize: 44 })
                    Circle().width(48).height(48).fill(Color.Transparent)
                      .stroke($r('app.color.os_link')).strokeWidth(2).opacity(this.selectedAvatar === url ? 1 : 0)
                  }.width(52).height(52)
                }.id(`team-avatar-preset-${OS_TEAM_AVATAR_PRESETS.indexOf(url)}`).width(52).height(52).padding(0).backgroundColor(Color.Transparent)
                  .onClick(() => this.selectedAvatar = url).enabled(!this.busy)
                  .accessibilityText($r('app.string.os_group_avatar')).accessibilityChecked(this.selectedAvatar === url)
              }
            }, (url: string) => url)
          }.columnsTemplate('1fr 1fr 1fr 1fr 1fr').height(52).width('100%').direction(this.ui.direction)
        }.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(32), bottom: LengthMetrics.vp(28) })
      }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
    }.id('team-avatar-editor').width('100%').height('76%').padding({ top: 8 }).backgroundColor($r('app.color.os_background'))
      .borderRadius({ topLeft: 18, topRight: 18 })
      .transition(TransitionEffect.move(TransitionEdge.BOTTOM).combine(TransitionEffect.OPACITY))
  }
  build() {
    Column() {
      Row() {
        Button({ type: ButtonType.Circle }) { OsIcon({ source: $r('app.media.os_close'), iconSize: 24, tint: Color.White }) }
          .width(44).height(44).backgroundColor(Color.Transparent).enabled(!this.busy)
          .accessibilityText($r('app.string.os_cancel')).onClick(() => this.onClose())
        Text($r('app.string.os_team_avatar')).fontSize(16).fontWeight(FontWeight.Medium).fontColor(Color.White)
          .layoutWeight(1).textAlign(TextAlign.Center)
        Blank().width(44)
      }.width('100%').height(60).direction(this.ui.direction).padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
      if (this.editing) { Blank().layoutWeight(1); this.editor() }
      else {
        Column({ space: 20 }) {
          TeamAvatar({ teamId: this.teamId, name: this.name, avatar: this.avatar, avatarSize: 300 })
          if (this.editable) {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 8 }) {
                OsIcon({ source: $r('app.media.os_team_edit'), iconSize: 20, tint: Color.White })
                Text($r('app.string.os_team_change_avatar')).fontSize(16).fontColor(Color.White)
              }.direction(this.ui.direction)
            }.height(44).padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) }).borderRadius(22)
              .backgroundColor($r('app.color.os_media_control_background')).clip(true)
              .onClick(() => { this.resetDraft(); this.setEditing(true) })
          }
        }.layoutWeight(1).justifyContent(FlexAlign.Center).width('100%')
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.os_media_background')).direction(this.ui.direction)
      .onAppear(() => { this.active = true; const identity = ChatCore.sdk; this.sessionValid = () => ChatCore.sdk === identity; this.currentAccount = ChatCore.sdk.loginService.getLoginUser() ?? ''; this.resetDraft(); this.editing = this.startEditing && this.editable })
      .onDisAppear(() => this.active = false)
  }
}
