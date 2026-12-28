/** 与旧群头像协议一致的五张固定预设；资源和 URL 配置由海外模块独立维护。 */
export const OS_TEAM_AVATAR_PRESETS: string[] = [
  'https://s.netease.im/safe/ABg8YjWQWvcqO6sAAAAAAAAAAAA?_im_url=1',
  'https://s.netease.im/safe/ABg8YjmQWvcqO6sAAAAAAAABAAA?_im_url=1',
  'https://s.netease.im/safe/ABg8YjyQWvcqO6sAAAAAAAABAAA?_im_url=1',
  'https://s.netease.im/safe/ABg8YkCQWvcqO6sAAAAAAAABAAA?_im_url=1',
  'https://s.netease.im/safe/ABg8YkSQWvcqO6sAAAAAAAABAAA?_im_url=1'
]
const TEAM_AVATAR_IMAGES: Resource[] = [
  $r('app.media.os_team_preset_0'), $r('app.media.os_team_preset_1'), $r('app.media.os_team_preset_2'),
  $r('app.media.os_team_preset_3'), $r('app.media.os_team_preset_4')
]

export function randomTeamAvatar(): string {
  return OS_TEAM_AVATAR_PRESETS[Math.floor(Math.random() * OS_TEAM_AVATAR_PRESETS.length)]
}

export function teamAvatarResource(avatar: string): Resource | undefined {
  const index = OS_TEAM_AVATAR_PRESETS.indexOf(avatar)
  return index >= 0 ? TEAM_AVATAR_IMAGES[index] : undefined
}
