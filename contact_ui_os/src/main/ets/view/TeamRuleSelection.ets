import { V2NIMTeam, V2NIMTeamType } from '@nimsdk/base'
import { ChatCore } from '@nimkit-overseas/chat_core_os'

/** 只保存本页在途选择，不复制SDK实体；旧缓存不覆盖刚提交的目标。 */
@ObservedV2
export class TeamRuleSelection {
  @Trace private targets: Map<string, number> = new Map<string, number>()
  @Trace pending: string = ''
  private active: boolean = false
  private generation: number = 0
  private accountId: string = ''
  private sameSdk: () => boolean = () => false
  private unsubscribe: () => void = () => {}

  private current(generation: number): boolean {
    try { return this.active && generation === this.generation && this.sameSdk() &&
      !!this.accountId && ChatCore.sdk.loginService.getLoginUser() === this.accountId }
    catch (_) { return false }
  }
  attach(teamId: string, teamType: V2NIMTeamType): void {
    this.detach()
    const sdk = ChatCore.sdk
    this.accountId = sdk.loginService.getLoginUser() ?? ''
    if (!teamId || !this.accountId) { return }
    this.active = true
    this.sameSdk = () => ChatCore.sdk === sdk
    const generation = this.generation
    const changed = (team: V2NIMTeam): void => {
      if (!this.current(generation) || team.teamId !== teamId || team.teamType !== teamType) { return }
      // 原生事件为权威更新；在途目标留到本次操作完成，后续远端变更正常接管。
      const next = new Map(this.targets)
      for (const field of ['joinMode', 'inviteMode', 'updateInfoMode', 'agreeMode', 'chatBannedMode']) {
        if (this.pending !== field && this.nativeValue(team, field) !== undefined) { next.delete(field) }
      }
      this.targets = next
    }
    sdk.teamService?.on('onTeamInfoUpdated', changed)
    this.unsubscribe = () => sdk.teamService?.off('onTeamInfoUpdated', changed)
  }
  private nativeValue(team: V2NIMTeam, field: string): number | undefined {
    if (field === 'joinMode') { return team.joinMode }
    if (field === 'inviteMode') { return team.inviteMode }
    if (field === 'updateInfoMode') { return team.updateInfoMode }
    if (field === 'agreeMode') { return team.agreeMode }
    if (field === 'chatBannedMode') { return team.chatBannedMode }
    return undefined
  }
  value(field: string, fallback: number): number { return this.targets.get(field) ?? fallback }
  matches(field: string, value: number, team?: V2NIMTeam): boolean {
    return (this.targets.get(field) ?? (team ? this.nativeValue(team, field) : undefined)) === value
  }
  reconcile(field: string, confirmed: number): void {
    if (this.pending === field || this.targets.get(field) !== confirmed) { return }
    const next = new Map(this.targets); next.delete(field); this.targets = next
  }
  async choose(field: string, value: number, apply: () => Promise<boolean>): Promise<boolean> {
    const generation = this.generation
    if (!this.current(generation) || this.pending) { return false }
    const previous = this.targets.get(field)
    const next = new Map(this.targets); next.set(field, value); this.targets = next
    this.pending = field
    let saved = false
    try { saved = await apply() } catch (_) { saved = false }
    if (!this.current(generation)) {
      if (generation === this.generation) { this.detach() }
      return false
    }
    if (!saved) {
      const rollback = new Map(this.targets)
      if (previous === undefined) { rollback.delete(field) } else { rollback.set(field, previous) }
      this.targets = rollback
    }
    this.pending = ''
    return saved
  }
  detach(): void {
    this.unsubscribe(); this.unsubscribe = () => {}
    this.generation++; this.active = false; this.sameSdk = () => false
    this.accountId = ''; this.pending = ''; this.targets = new Map<string, number>()
  }
}
