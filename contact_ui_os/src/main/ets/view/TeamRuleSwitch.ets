import { V2NIMTeamAgreeMode, V2NIMTeamChatBannedMode, V2NIMTeamJoinMode } from '@nimsdk/base'
import { ContactState } from '../state/ContactState'
import { TeamSetting } from './TeamWidgets'
import { TeamRuleSelection } from './TeamRuleSelection'

/** 直接观察本页在途目标，避免Builder把初次checked值捕获到SDK读回才刷新。 */
@ComponentV2
export struct TeamRuleSwitch {
  @Param title: ResourceStr = ''
  @Param teamId: string = ''
  @Param field: string = ''
  @Param @Require rules: TeamRuleSelection
  @Local state: ContactState = ContactState.shared
  @Event onToggle: (value: boolean) => void = () => {}
  @Computed get checked(): boolean {
    const team = this.state.team(this.teamId)
    if (this.field === 'chatBannedMode') {
      return this.rules.value(this.field, team?.chatBannedMode ?? V2NIMTeamChatBannedMode.V2NIM_TEAM_CHAT_BANNED_MODE_UNBAN) !==
        V2NIMTeamChatBannedMode.V2NIM_TEAM_CHAT_BANNED_MODE_UNBAN
    }
    if (this.field === 'joinMode') {
      return this.rules.value(this.field, team?.joinMode ?? V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE) !==
        V2NIMTeamJoinMode.V2NIM_TEAM_JOIN_MODE_FREE
    }
    return this.rules.value(this.field, team?.agreeMode ?? V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_AUTH) ===
      V2NIMTeamAgreeMode.V2NIM_TEAM_AGREE_MODE_AUTH
  }
  build() {
    TeamSetting({ title: this.title, toggle: true, checked: this.checked,
      blocked: this.state.busy || this.rules.pending.length > 0,
      onToggle: (value: boolean) => this.onToggle(value) })
      .id(`team-rule-switch-${this.field}`).accessibilityChecked(this.checked)
  }
}
