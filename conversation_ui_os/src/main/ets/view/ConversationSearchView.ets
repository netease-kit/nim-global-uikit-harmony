import { LengthMetrics } from '@kit.ArkUI'
import { V2NIMFriend, V2NIMUser, V2NIMTeam } from '@nimsdk/base'
import { OsAvatar, OsTeamAvatar, OsEmpty, OsGlassButton, OsIcon, OsSearchField, OsUiState, osAvatarName, osDisplayAvatar } from '@nimkit-overseas/chat_core_os'
import { conversationFriendName, conversationSearchFriends, conversationSearchTeams,
  conversationHighlight, ConversationHighlightPart } from './ConversationPresentation'

@ComponentV2
export struct ConversationSearchView {
  @Param value: string = ''
  @Param friends: V2NIMFriend[] = []
  @Param users: V2NIMUser[] = []
  @Param teams: V2NIMTeam[] = []
  @Param recent: string[] = []
  @Event onChange: (value: string) => void = () => {}
  @Event onBack: () => void = () => {}
  @Event onRemember: (value: string) => void = () => {}
  @Event onRemoveRecent: (value: string) => void = () => {}
  @Event onContact: (accountId: string) => void = () => {}
  @Event onTeam: (team: V2NIMTeam) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared

  private focusTimer: number = -1

  aboutToAppear(): void {
    this.focusTimer = setTimeout(() => {
      this.focusTimer = -1
      this.getUIContext().getFocusController().requestFocus('conversation-search-input')
    }, 240)
  }
  private cancelFocus(): void {
    if (this.focusTimer >= 0) { clearTimeout(this.focusTimer); this.focusTimer = -1 }
  }
  aboutToDisappear(): void { this.cancelFocus() }
  private leave(): void {
    this.cancelFocus()
    this.getUIContext().getFocusController().clearFocus()
    this.onBack()
  }

  @Computed get matchingFriends(): V2NIMFriend[] {
    return conversationSearchFriends(this.friends, this.users, this.value)
  }
  @Computed get matchingDiscussions(): V2NIMTeam[] {
    return conversationSearchTeams(this.teams, this.value, true)
  }
  @Computed get matchingGroups(): V2NIMTeam[] {
    return conversationSearchTeams(this.teams, this.value, false)
  }
  private user(friend: V2NIMFriend): V2NIMUser | undefined {
    return this.users.find((user: V2NIMUser) => user.accountId === friend.accountId)
  }
  private openContact(friend: V2NIMFriend): void {
    this.cancelFocus()
    this.onRemember(this.value)
    this.getUIContext().getFocusController().clearFocus()
    this.onContact(friend.accountId)
  }
  private openTeam(team: V2NIMTeam): void {
    this.cancelFocus()
    this.onRemember(this.value)
    this.getUIContext().getFocusController().clearFocus()
    this.onTeam(team)
  }

  @Builder
  private highlighted(value: string) {
    Text() {
      ForEach(conversationHighlight(value, this.value), (part: ConversationHighlightPart, index: number) => {
        Span(part.text).fontColor(part.highlighted ? $r('app.color.os_link') : $r('app.color.os_text_primary'))
      }, (part: ConversationHighlightPart, index: number) => `${index}:${part.text}`)
    }.fontSize(15).direction(this.ui.direction).textAlign(TextAlign.Start)
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
  }

  @Builder
  private heading(title: Resource) {
    Row() {
      Text(title).fontSize(12).fontColor($r('app.color.os_profile_sign'))
        .direction(this.ui.direction).textAlign(TextAlign.Start)
    }.direction(this.ui.direction).width('100%').height(33)
      .border({ width: { bottom: 1 }, color: $r('app.color.os_border') })
  }

  @Builder
  private searchHeader() {
    Row({ space: 12 }) {
      OsGlassButton({ source: $r('app.media.os_chat_back'), label: $r('app.string.os_back'), iconSize: 24, onPress: () => this.leave() })
      OsSearchField({ value: this.value, placeholder: $r('app.string.os_search'), inputId: 'conversation-search-input',
        onChange: (value: string) => this.onChange(value), onSubmit: () => {
          this.cancelFocus()
          this.getUIContext().getFocusController().clearFocus()
        } }).layoutWeight(1)
    }.direction(this.ui.direction).width('100%').height(60).margin({ bottom: 12 })
      .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
  }

  @Builder
  private recentRow(term: string) {
    Row({ space: 12 }) {
      Row({ space: 12 }) {
        Stack() {
          OsIcon({ source: $r('app.media.os_clock'), iconSize: 20, tint: $r('app.color.os_text_secondary') })
        }.width(40).height(40).borderRadius(20).backgroundColor($r('app.color.os_surface'))
        Text(term).fontSize(15).fontColor($r('app.color.os_text_primary'))
          .direction(this.ui.direction).textAlign(TextAlign.Start).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.direction(this.ui.direction).layoutWeight(1).height(64).onClick(() => this.onChange(term))
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: $r('app.media.os_close'), iconSize: 16, tint: $r('app.color.os_text_secondary') })
      }.width(40).height(40).backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.os_remove')).onClick(() => this.onRemoveRecent(term))
    }.direction(this.ui.direction).width('100%').height(64)
  }

  @Builder
  private friendRow(friend: V2NIMFriend) {
    Row({ space: 12 }) {
      OsAvatar({ accountId: friend.accountId, name: osAvatarName(friend.accountId, this.user(friend), friend),
        avatar: osDisplayAvatar(this.user(friend), friend), avatarSize: 40 })
      Column({ space: 4 }) {
        this.highlighted(conversationFriendName(friend, this.users))
        if (!conversationFriendName(friend, this.users).toLocaleLowerCase().includes(this.value.trim().toLocaleLowerCase())) {
          this.highlighted(friend.accountId)
        }
      }.layoutWeight(1).height(64).justifyContent(FlexAlign.Center)
        .border({ width: { bottom: 1 }, color: $r('app.color.os_border') })
    }.direction(this.ui.direction).height(64).width('100%').onClick(() => this.openContact(friend))
  }

  @Builder
  private teamRow(team: V2NIMTeam) {
    Row({ space: 12 }) {
      OsTeamAvatar({ teamId: team.teamId, name: team.name, avatar: team.avatar, avatarSize: 40 })
      Column({ space: 4 }) {
        this.highlighted(team.name || team.teamId)
        if (!team.name.toLocaleLowerCase().includes(this.value.trim().toLocaleLowerCase())) {
          this.highlighted(team.teamId)
        }
      }.layoutWeight(1).height(64).justifyContent(FlexAlign.Center)
        .border({ width: { bottom: 1 }, color: $r('app.color.os_border') })
    }.direction(this.ui.direction).height(64).width('100%').onClick(() => this.openTeam(team))
  }

  build() {
    Column() {
      this.searchHeader()
      if (this.value.trim().length === 0) {
        List() {
          ListItem() { this.heading($r('app.string.os_recent')) }
          ForEach(this.recent, (term: string) => {
            ListItem() { this.recentRow(term) }
          }, (term: string) => term)
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
          .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      } else if (this.matchingFriends.length + this.matchingDiscussions.length + this.matchingGroups.length === 0) {
        OsEmpty({ title: $r('app.string.os_no_results') }).layoutWeight(1)
      } else {
        List() {
          if (this.matchingFriends.length > 0) {
            ListItem() { this.heading($r('app.string.os_friend_section')) }
            ForEach(this.matchingFriends, (friend: V2NIMFriend) => {
              ListItem() { this.friendRow(friend) }
            }, (friend: V2NIMFriend) => friend.accountId)
          }
          if (this.matchingDiscussions.length > 0) {
            ListItem() { this.heading($r('app.string.os_discussion')) }
            ForEach(this.matchingDiscussions, (team: V2NIMTeam) => {
              ListItem() { this.teamRow(team) }
            }, (team: V2NIMTeam) => `${team.teamType}:${team.teamId}`)
          }
          if (this.matchingGroups.length > 0) {
            ListItem() { this.heading($r('app.string.os_advanced_group')) }
            ForEach(this.matchingGroups, (team: V2NIMTeam) => {
              ListItem() { this.teamRow(team) }
            }, (team: V2NIMTeam) => `${team.teamType}:${team.teamId}`)
          }
          ListItem() { Row() {}.height(32).width('100%') }
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
          .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
      }
    }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
  }
}
