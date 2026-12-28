import { avatarInitials, avatarColorIndex } from '../utils/OsDisplay'
import { OsUiState } from '../state/OsUiState'

const AVATAR_COLORS: Resource[] = [
  $r('app.color.os_avatar_0'), $r('app.color.os_avatar_1'), $r('app.color.os_avatar_2'),
  $r('app.color.os_avatar_3'), $r('app.color.os_avatar_4'), $r('app.color.os_avatar_5'),
  $r('app.color.os_avatar_6'), $r('app.color.os_avatar_7'), $r('app.color.os_avatar_8'),
  $r('app.color.os_avatar_9')
]

@ComponentV2
export struct OsAvatar {
  @Param accountId: string = ''
  @Param name: string = ''
  @Param avatar: string = ''
  @Param avatarSize: number = 40
  @Param online: boolean = false
  @Param offline: boolean = false
  @Param onlineColor: ResourceColor = $r('app.color.os_online')
  @Param onlineBorderColor: ResourceColor = $r('app.color.os_surface')
  @Local ui: OsUiState = OsUiState.shared
  @Local failed: boolean = false
  @Monitor('avatar')
  resetImage(): void { this.failed = false }
  build() {
    Stack({ alignContent: this.ui.direction === Direction.Rtl ? Alignment.BottomStart : Alignment.BottomEnd }) {
      Stack() {
        Text(avatarInitials(this.name, this.accountId))
          .fontSize(this.avatarSize * 0.35)
          .fontColor($r('app.color.os_on_avatar'))
          .maxLines(1)
        if (this.avatar.length > 0 && !this.failed) {
          Image(this.avatar)
            .width(this.avatarSize).height(this.avatarSize)
            .objectFit(ImageFit.Cover)
            .onError(() => { this.failed = true })
            .draggable(false)
        }
      }
      .width(this.avatarSize).height(this.avatarSize)
      .backgroundColor(AVATAR_COLORS[avatarColorIndex(this.accountId, AVATAR_COLORS.length)])
      .borderRadius(this.avatarSize / 2)
      .clip(true)
      if (this.online || this.offline) {
        Blank().width(this.avatarSize / 5).height(this.avatarSize / 5)
          .backgroundColor(this.online ? this.onlineColor : $r('app.color.os_offline')).borderRadius(this.avatarSize / 10)
          .border({ width: this.avatarSize / 40, color: this.onlineBorderColor })
          .hitTestBehavior(HitTestMode.None).focusable(false).accessibilityLevel('no')
      }
    }
    .width(this.avatarSize).height(this.avatarSize)
    .clip(false)
  }
}
