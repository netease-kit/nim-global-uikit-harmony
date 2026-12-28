import { LengthMetrics } from '@kit.ArkUI'
import { V2NIMUser, V2NIMFriend, V2NIMTeamMember } from '@nimsdk/base'
import { OsAvatar, OsIcon, OsSearchField, OsUiState, ChatCore, OsPersonSearchResult, osPersonSearch, OsSearchName } from '@nimkit-overseas/chat_core_os'
import { ChatSession } from '../state/ChatSession'
import { MessageState } from '../state/MessageState'
import { ForwardSectionRow, forwardSectionRows } from './ForwardPresentation'

/** @成员在原生底部面板点击即插入，由会话维护原mention区间。 */
@ComponentV2
export struct MentionPicker {
  @Param @Require session: ChatSession
  @Local state: MessageState = MessageState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local memberFilter: string = ''
  @Local sheetOpen: boolean = false
  @Local mentionFriends: V2NIMFriend[] = []
  @Local mentionMembers: V2NIMTeamMember[] = []
  private identityGeneration: number = 0
  @Event onSelected: () => void = () => {}
  private dismissedStart: number = -1
  private restoringEditor: boolean = false

  aboutToAppear(): void { this.syncVisibility() }
  aboutToDisappear(): void { this.sheetOpen = false; this.clearIdentities() }
  @Monitor('session.draft', 'session.cursorPosition', 'session.inputAllowed', 'session.isGroup')
  private syncVisibility(): void {
    const start = this.session.mentionStart
    if (!this.session.inputAllowed || !this.session.isGroup || start < 0) {
      this.dismissedStart = -1
      this.sheetOpen = false
      this.clearIdentities()
      return
    }
    if (!this.sheetOpen && this.dismissedStart !== start) {
      this.memberFilter = this.session.mentionQuery
      this.getUIContext().getFocusController().clearFocus()
      this.sheetOpen = true
      this.loadIdentities()
    }
  }
  @Monitor('session.mentionUsers', 'session.team', 'session', 'state.accountId')
  private refreshIdentities(): void {
    if (this.sheetOpen) { this.loadIdentities() } else { this.clearIdentities() }
  }
  private clearIdentities(): void {
    this.identityGeneration++
    this.mentionFriends = []; this.mentionMembers = []
  }
  /** 仅在面板存活期持有SDK原实体引用，不修改会话与消息State。 */
  private async loadIdentities(): Promise<void> {
    const generation = ++this.identityGeneration
    const session = this.session
    const accountId = this.state.accountId
    let isSdkCurrent: () => boolean
    try {
      const identity = ChatCore.sdk
      isSdkCurrent = () => ChatCore.sdk === identity
    } catch (error) { return }
    const ids = session.mentionUsers.map((user: V2NIMUser): string => user.accountId)
    this.mentionFriends = this.state.friends.filter((friend: V2NIMFriend): boolean => ids.includes(friend.accountId))
    this.mentionMembers = []
    for (let offset = 0; offset < ids.length; offset += 100) {
      if (!this.identityCurrent(generation, session, accountId, isSdkCurrent)) { return }
      const batch = ids.slice(offset, offset + 100)
      try {
        const friends = await ChatCore.sdk.friendService!.getFriendByIds(batch)
        if (!this.identityCurrent(generation, session, accountId, isSdkCurrent)) { return }
        this.mentionFriends = this.mentionFriends.filter((friend: V2NIMFriend): boolean => !batch.includes(friend.accountId)).concat(friends)
      } catch (error) { /* 失败保留已有SDK身份，按用户昵称/ID回退。 */ }
      if (!this.identityCurrent(generation, session, accountId, isSdkCurrent)) { return }
      if (session.team) {
        try {
          const members = await ChatCore.sdk.teamService!.getTeamMemberListByIds(session.team.teamId, session.team.teamType, batch)
          if (!this.identityCurrent(generation, session, accountId, isSdkCurrent)) { return }
          this.mentionMembers = this.mentionMembers.concat(members)
        } catch (error) { /* 群昵称补齐失败不阻断原成员选择。 */ }
      }
    }
  }
  private identityCurrent(generation: number, session: ChatSession, accountId: string, isSdkCurrent: () => boolean): boolean {
    if (!this.sheetOpen || generation !== this.identityGeneration || this.session !== session || this.state.accountId !== accountId) { return false }
    try { return isSdkCurrent() && ChatCore.sdk.loginService.getLoginUser() === accountId } catch (error) { return false }
  }
  private memberSearch(user: V2NIMUser): OsPersonSearchResult {
    if (!this.memberFilter.trim()) {
      const result = new OsPersonSearchResult()
      result.primaryText = user.name || user.accountId
      return result
    }
    return osPersonSearch(user.accountId, this.memberFilter, user,
      this.mentionFriends.find((friend: V2NIMFriend): boolean => friend.accountId === user.accountId),
      this.mentionMembers.find((member: V2NIMTeamMember): boolean => member.accountId === user.accountId), user.accountId === this.state.accountId)
  }
  private mentionUsers(): V2NIMUser[] {
    return this.session.mentionUsers.filter((user: V2NIMUser): boolean => user.accountId !== this.state.accountId && this.memberSearch(user).matches)
  }
  @Computed get memberRows(): ForwardSectionRow<V2NIMUser>[] {
    return forwardSectionRows(this.mentionUsers(), (user: V2NIMUser): string => this.memberSearch(user).primaryText)
  }
  private showAll(): boolean { return this.session.canMentionEveryone && !this.memberFilter.trim() }
  private mention(user: V2NIMUser): void {
    if (!this.session.inputAllowed || this.session.mentionStart < 0) { return }
    const current = this.session.mentionUsers.find((item: V2NIMUser): boolean => item.accountId === user.accountId)
    if (!current || current.accountId === this.state.accountId) { return }
    this.session.insertMention(current.accountId, current.name || current.accountId)
    this.restoringEditor = true
    this.sheetOpen = false
  }
  private mentionEveryone(): void {
    if (!this.session.inputAllowed || this.session.mentionStart < 0 || !this.session.canMentionEveryone) { return }
    const name = this.getUIContext().getHostContext()?.resourceManager.getStringSync($r('app.string.os_msg_mention_all').id) ?? 'All'
    this.session.insertMention('', name, true)
    this.restoringEditor = true
    this.sheetOpen = false
  }
  private disappeared(): void {
    this.dismissedStart = this.session.mentionStart
    this.sheetOpen = false
    this.memberFilter = ''
    this.clearIdentities()
    if (this.restoringEditor) { this.restoringEditor = false; this.onSelected() }
  }
  @Builder private sectionTitle(label: string) {
    Text(label).fontSize(12).fontColor($r('app.color.os_text_tertiary')).width('100%').height(48)
      .direction(this.ui.direction).textAlign(TextAlign.Start)
      .padding({ top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(4) })
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
  }
  @Builder private memberRow(user: V2NIMUser) {
    Row({ space: 12 }) {
      OsAvatar({ accountId: user.accountId, name: user.name ?? '', avatar: user.avatar ?? '', avatarSize: 40 })
      Column() {
        OsSearchName({ name: this.memberSearch(user).primaryText, query: this.memberFilter,
          secondaryText: this.memberSearch(user).secondaryText, fontSize: 17 })
      }.justifyContent(FlexAlign.Center).layoutWeight(1).height(64)
        .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
    }.id(`mention-target-${user.accountId}`).direction(this.ui.direction).height(64).width('100%')
      .onClick(() => this.mention(user))
  }
  @Builder private picker() {
    Column() {
      Row() {
        OsSearchField({ value: this.memberFilter, inputId: 'mention-search', placeholder: $r('app.string.os_search'),
          placeholderTint: $r('app.color.os_text_tertiary'), onChange: (value: string) => { this.memberFilter = value } })
      }.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(22), bottom: LengthMetrics.vp(10) })
      List() {
        if (this.showAll()) {
          ListItem() {
            Column() {
              Row({ space: 12 }) {
                Stack() { OsIcon({ source: $r('app.media.os_contact_entry_group'), iconSize: 24, tint: $r('app.color.os_on_avatar') }) }
                  .width(40).height(40).borderRadius(20).backgroundColor($r('app.color.os_link'))
                Text($r('app.string.os_msg_mention_all')).fontSize(17)
                  .fontColor($r('app.color.os_text_primary'))
                  .layoutWeight(1).height(64).direction(this.ui.direction).textAlign(TextAlign.Start)
                  .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
              }.id('mention-target-everyone').direction(this.ui.direction).width('100%').height(64)
                .onClick(() => this.mentionEveryone())
            }.width('100%')
          }
        }
        ForEach(this.memberRows, (row: ForwardSectionRow<V2NIMUser>) => {
          ListItem() {
            Column() {
              if (row.startsSection) { this.sectionTitle(row.section) }
              this.memberRow(row.item)
            }.width('100%')
          }
        }, (row: ForwardSectionRow<V2NIMUser>): string => row.item.accountId)
        if (this.memberRows.length === 0 && !this.showAll()) {
          ListItem() {
            Text($r('app.string.os_msg_no_results')).fontSize(12).fontColor($r('app.color.os_text_tertiary')).height(64)
          }
        }
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off).contentEndOffset(40)
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
    }.direction(this.ui.direction).width('100%').height('100%').backgroundColor($r('app.color.os_background'))
  }
  build() {
    Stack() {}.width('100%').height(0)
      .bindSheet(this.sheetOpen, this.picker, { height: '73.2265%', dragBar: false, showClose: false,
        preferType: SheetType.BOTTOM, backgroundColor: $r('app.color.os_background'), maskColor: $r('app.color.os_overlay'),
        keyboardAvoidMode: SheetKeyboardAvoidMode.RESIZE_ONLY, onDisappear: () => this.disappeared() })
  }
}
