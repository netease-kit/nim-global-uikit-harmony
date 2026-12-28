import { LengthMetrics } from '@kit.ArkUI'
import { V2NIMUser, V2NIMTeam } from '@nimsdk/base'
import { ChatCore, OsDestinationHeader, OsAvatar, OsTeamAvatar, OsMetrics, OsSearchField, OsUiState,
  OsWindowSurface, OsWindowSurfaceKind, RouteNames } from '@nimkit-overseas/chat_core_os'
import { ContactState, ContactRouteParams } from '../state/ContactState'
import { openContactProfile, openProfileChat } from '../view/ProfileNavigation'
import { teamConversationId } from '../view/TeamConversationId'
import { ContactSearchHistory } from '../view/ContactSearchHistory'
import { ContactRecentSearches } from '../view/ContactRecentSearches'

/** 精准查询只展示一个原生结果；点击才记录关键词并按关系导航，不代替用户发申请。 */
@ComponentV2
export struct IdentitySearchPage {
  @Param kind: string = 'user'
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local query: string = ''
  @Local loading: boolean = false
  @Local missing: boolean = false
  @Local resultUser: V2NIMUser | undefined = undefined
  @Local resultTeam: V2NIMTeam | undefined = undefined
  private resultAccount: string = ''
  @Local recentTerms: string[] = []
  private history: ContactSearchHistory = new ContactSearchHistory()
  private stack: NavPathStack = new NavPathStack()
  private active: boolean = false
  private generation: number = 0
  private surfaceId: number = OsWindowSurface.allocate()

  private accepts(token: number, query: string, account: string): boolean {
    return this.active && token === this.generation && this.query.trim() === query && this.state.currentAccountId === account
  }
  private updateQuery(value: string): void {
    this.generation++; this.query = value; this.loading = false; this.missing = false
    this.resultUser = undefined; this.resultTeam = undefined
  }
  private activate(): void { this.active = true; this.generation++; this.loading = false }
  private deactivate(): void { this.active = false; this.generation++; this.loading = false }
  private navigate(name: string, params: ContactRouteParams): void {
    this.active = false; this.generation++; this.loading = false
    if (name === RouteNames.CONTACT_INFO || name === RouteNames.GROUP_PROFILE) {
      openContactProfile(this.stack, name, params)
    } else { this.stack.pushPathByName(name, params) }
  }
  private async submit(): Promise<void> {
    const query = this.query.trim()
    const account = this.state.currentAccountId
    if (!this.active || this.loading || !query || !account) { return }
    const token = ++this.generation
    this.loading = true; this.missing = false
    this.resultUser = undefined; this.resultTeam = undefined; this.resultAccount = account
    try {
      if (this.kind === 'user') {
        if (query === account && this.state.user(account)) { this.resultUser = this.state.user(account); return }
        await this.state.onFindUser(query)
        if (!this.accepts(token, query, account)) { return }
        if (this.state.foundUser?.accountId === query) {
          this.resultUser = this.state.foundUser
        } else { this.missing = true }
      } else {
        await this.state.onFindTeam(query)
        if (!this.accepts(token, query, account)) { return }
        if (this.state.foundTeam?.teamId === query) {
          this.resultTeam = this.state.foundTeam
        } else { this.missing = true }
      }
    } catch (_) {
      if (this.accepts(token, query, account)) { this.missing = true }
    } finally {
      if (token === this.generation) { this.loading = false }
    }
  }
  private title(): Resource { return this.kind === 'group' ? $r('app.string.os_search_group') : $r('app.string.os_search_people') }
  private placeholder(): Resource { return this.title() }
  private showsRequest(): boolean {
    if (this.kind === 'user') { return !!this.resultUser && this.resultUser.accountId !== this.state.currentAccountId && !this.state.friend(this.resultUser.accountId) }
    return !!this.resultTeam && !(this.state.team(this.resultTeam.teamId) ?? this.resultTeam).isValidTeam
  }
  private openResult(): void {
    if (!this.active || this.resultAccount !== this.state.currentAccountId) { return }
    const query = this.query.trim()
    if (this.resultUser?.accountId === query) {
      this.history.remember(query); this.recentTerms = this.history.terms
      this.getUIContext().getFocusController().clearFocus()
      this.navigate(query === this.state.currentAccountId ? RouteNames.MINE_INFO : RouteNames.CONTACT_INFO, new ContactRouteParams(query))
    } else if (this.resultTeam?.teamId === query) {
      const team = this.state.team(query) ?? this.resultTeam
      this.history.remember(query); this.recentTerms = this.history.terms
      this.getUIContext().getFocusController().clearFocus()
      if (team.isValidTeam) {
        this.deactivate(); openProfileChat(this.stack, teamConversationId(team.teamId, team.teamType))
      } else { this.navigate(RouteNames.GROUP_PROFILE, new ContactRouteParams('', query)) }
    }
  }
  @Builder private result() {
    if (this.resultUser || this.resultTeam) {
      Row({ space: 12 }) {
        if (this.resultUser) {
          OsAvatar({ accountId: this.resultUser.accountId, name: this.state.avatarName(this.resultUser.accountId),
            avatar: this.state.avatar(this.resultUser.accountId), avatarSize: 40 })
        } else if (this.resultTeam) {
          OsTeamAvatar({ teamId: this.resultTeam.teamId, name: this.resultTeam.name, avatar: this.resultTeam.avatar ?? '', avatarSize: 40 })
        }
        Column({ space: 4 }) {
          Text(this.resultUser ? this.state.name(this.resultUser.accountId) : this.resultTeam?.name ?? '')
            .fontSize(16).lineHeight(20).fontColor($r('app.color.os_text_primary')).width('100%')
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Start)
          Text(this.resultUser ? $r('app.string.os_search_result_id', this.resultUser.accountId) :
            $r('app.string.os_search_result_group_id', this.resultTeam?.teamId ?? ''))
            .fontSize(13).lineHeight(18).fontColor($r('app.color.os_text_secondary')).width('100%')
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Start)
        }.direction(this.ui.direction).layoutWeight(1)
        if (this.showsRequest()) {
          Text(this.kind === 'user' ? $r('app.string.os_add_friend') : $r('app.string.os_request'))
            .fontSize(14).fontColor($r('app.color.os_link')).height(31).textAlign(TextAlign.Center)
            .padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12) })
            .backgroundColor($r('app.color.os_profile_badge_background')).borderRadius(16)
        }
      }.id(`identity-${this.kind}-result`).width('100%').height(64).direction(this.ui.direction)
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) }).onClick(() => this.openResult())
      Divider().strokeWidth(0.5).color($r('app.color.os_border'))
        .margin({ start: LengthMetrics.vp(72), end: LengthMetrics.vp(20) })
    }
  }

  build() {
    NavDestination() {
      Column() {
        OsDestinationHeader({ title: this.title(), centered: true, onBack: () => this.stack.pop() })
        Row() {
          OsSearchField({ value: this.query, placeholder: this.placeholder(), inputId: `identity-${this.kind}-input`,
            submitOnIcon: true, searching: this.loading,
            onChange: (value: string) => this.updateQuery(value), onSubmit: () => { this.submit() } })
        }.width('100%').padding({ start: LengthMetrics.vp(OsMetrics.pageInset), end: LengthMetrics.vp(OsMetrics.pageInset),
          top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(12) })
        this.result()
        if (!this.query.trim()) {
          ContactRecentSearches({ terms: this.recentTerms,
            onSelect: term => { this.updateQuery(term); this.submit() },
            onRemove: term => { this.history.remove(term); this.recentTerms = this.history.terms },
            onClear: () => { this.history.clear(); this.recentTerms = this.history.terms } })
        }
        Blank().layoutWeight(1)
      }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).backgroundColor($r('app.color.os_background'))
      .onReady((context: NavDestinationContext) => { this.stack = context.pathStack })
      .onWillShow(() => {
        if (this.resultAccount && this.resultAccount !== this.state.currentAccountId) { this.updateQuery('') }
        this.history.restore(getContext(this), ChatCore.appKey, this.state.currentAccountId, this.kind)
        this.recentTerms = this.history.terms
        this.activate(); OsWindowSurface.shared.show(this.surfaceId, OsWindowSurfaceKind.Plain)
      })
      .onHidden(() => { this.deactivate(); OsWindowSurface.shared.hide(this.surfaceId) })
      .onDisAppear(() => { this.deactivate(); OsWindowSurface.shared.hide(this.surfaceId) })
  }
}
