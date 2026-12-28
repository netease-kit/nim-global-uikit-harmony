import { teamAvatarResource } from '../config/OsTeamAvatarPresets'
import { OsAvatar } from './OsAvatar'

/** 预设离线显示本地图片；保存协议始终使用跨端可访问的 HTTPS URL。 */
@ComponentV2
export struct OsTeamAvatar {
  @Param teamId: string = ''
  @Param name: string = ''
  @Param avatar: string = ''
  @Param avatarSize: number = 40
  build() {
    if (teamAvatarResource(this.avatar) !== undefined) {
      Image(teamAvatarResource(this.avatar))
        .width(this.avatarSize).height(this.avatarSize).objectFit(ImageFit.Cover)
        .borderRadius(this.avatarSize / 2).clip(true).draggable(false)
    } else {
      OsAvatar({ accountId: this.teamId, name: this.name, avatar: this.avatar, avatarSize: this.avatarSize })
    }
  }
}
