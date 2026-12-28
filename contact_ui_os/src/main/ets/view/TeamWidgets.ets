import { compareTeamMembers } from './TeamMemberOrder'
import { LengthMetrics } from '@kit.ArkUI'
import { pasteboard } from '@kit.BasicServicesKit'
import { osMemberCount } from '@nimkit-overseas/chat_core_os'
import { V2NIMTeamMember, V2NIMTeamMemberRole } from '@nimsdk/base'
import { OsAvatar, OsTeamAvatar, OsIcon, OsUiState, OsSearchName, osPersonSearch } from '@nimkit-overseas/chat_core_os'
import { ContactState } from '../state/ContactState'

@ComponentV2
export struct TeamSection {
  @Param title: ResourceStr = ''
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Row() {
      Text(this.title).fontSize(20).lineHeight(28).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.os_text_primary')).direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
    }.direction(this.ui.direction).width('100%').height(41)
      .border({ width: { bottom: 1 }, color: $r('app.color.os_border') })
  }
}

@ComponentV2
export struct TeamSetting {
  @Param title: ResourceStr = ''
  @Param detail: ResourceStr = ''
  @Param available: boolean = true
  @Param blocked: boolean = false
  @Param destructive: boolean = false
  @Param toggle: boolean = false
  @Param checked: boolean = false
  @Event onPress: () => void = () => {}
  @Event onToggle: (value: boolean) => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Row({ space: 10 }) {
      Text(this.title).fontSize(16).fontColor(this.destructive ? $r('app.color.os_danger') : $r('app.color.os_text_primary'))
        .lineHeight(24).maxLines(2).direction(this.ui.direction).textAlign(TextAlign.Start).layoutWeight(1)
      if (this.toggle) {
        Toggle({ type: ToggleType.Switch, isOn: this.checked }).selectedColor($r('app.color.os_link'))
          .enabled(this.available).focusable(!this.blocked)
          .hitTestBehavior(this.blocked ? HitTestMode.None : HitTestMode.Default).onChange(value => {
            // 原生isOn状态回填也会触发onChange，仅分发真正发生变化的值。
            if (this.available && !this.blocked && value !== this.checked) { this.onToggle(value) }
          })
      } else {
        if (this.detail !== '') {
          Text(this.detail).fontSize(14).fontColor($r('app.color.os_text_tertiary')).maxLines(1)
            .direction(this.ui.direction).textAlign(TextAlign.End)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '42%' })
        }
        OsIcon({ source: $r('app.media.os_chevron_end'),
          iconSize: 16, tint: $r('app.color.os_text_tertiary') })
      }
    }.direction(this.ui.direction).width('100%').constraintSize({ minHeight: 56 })
      .hitTestBehavior(this.blocked ? HitTestMode.Block : HitTestMode.Default)
      .opacity(this.available ? 1 : 0.4).onClick(() => { if (this.available && !this.blocked && !this.toggle) { this.onPress() } })
  }
}

/** 群头像只使用固定预设或群资料 URL，不取成员头像。 */
@ComponentV2
export struct TeamAvatar {
  @Param teamId: string = ''
  @Param name: string = ''
  @Param avatar: string = ''
  @Param avatarSize: number = 80
  build() {
    OsTeamAvatar({ teamId: this.teamId, name: this.name, avatar: this.avatar, avatarSize: this.avatarSize })
  }
}

@ComponentV2
export struct TeamMemberRow {
  @Require @Param member: V2NIMTeamMember
  @Param teamId: string = ''
  @Param query: string = ''
  @Param removable: boolean = false
  @Event onPress: () => void = () => {}
  @Event onRemove: () => void = () => {}
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local swiping: boolean = false
  private role(): ResourceStr {
    if (this.member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER) { return $r('app.string.os_group_owner_role') }
    if (this.member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_MANAGER) { return $r('app.string.os_group_admin_role') }
    return ''
  }
  private secondary(): string {
    return osPersonSearch(this.member.accountId, this.query, this.state.user(this.member.accountId),
      this.state.friend(this.member.accountId), this.member,
      this.member.accountId === this.state.currentAccountId).secondaryText
  }
  @Builder private swipeTray() {
    Row() {
      Button({ type: ButtonType.Circle }) {
        OsIcon({ source: $r('app.media.os_conversation_swipe_delete'), iconSize: 24, tint: $r('app.color.os_on_avatar') })
      }.width(40).height(40).padding(0).backgroundColor($r('app.color.os_danger'))
        .accessibilityText($r('app.string.os_remove_member')).onClick(() => this.onRemove())
    }.width(56).height(68).justifyContent(FlexAlign.Center)
  }
  @Builder private rowSurface() {
    Row({ space: 8 }) {
      Row({ space: 12 }) {
        OsAvatar({ accountId: this.member.accountId, name: this.state.avatarName(this.member.accountId),
          avatar: this.state.avatar(this.member.accountId), avatarSize: 40 })
        Column({ space: 3 }) {
          OsSearchName({ name: this.state.name(this.member.accountId, this.teamId), query: this.query,
            secondaryText: this.secondary() })
        }.direction(this.ui.direction).layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.role() !== '') {
          Text(this.role()).fontSize(13).lineHeight(20)
            .fontColor(this.member.memberRole === V2NIMTeamMemberRole.V2NIM_TEAM_MEMBER_ROLE_OWNER ?
              $r('app.color.os_link') : $r('app.color.os_text_primary'))
            .padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8), top: LengthMetrics.vp(2), bottom: LengthMetrics.vp(2) })
            .border({ width: 1, color: $r('app.color.os_border'), radius: 14 }).borderRadius(14)
            .direction(this.ui.direction).maxLines(1)
        }
      }.id(`team-member-${this.member.accountId}`).direction(this.ui.direction).layoutWeight(1)
        .constraintSize({ minHeight: 68 })
        .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(8), bottom: LengthMetrics.vp(8) })
        .accessibilityText(this.state.name(this.member.accountId, this.teamId)).onClick(() => this.onPress())
    }.direction(this.ui.direction).width('100%').height(68)
      .backgroundColor(this.swiping ? $r('app.color.os_surface') : Color.Transparent)
      .borderRadius(this.swiping ? 20 : 0).clip(this.swiping)
  }
  build() {
    if (this.removable) {
      ListItem() { this.rowSurface() }
        .swipeAction({ end: this.swipeTray, onOffsetChange: (offset: number) => {
          const swiping = Math.abs(offset) > 0.5
          if (this.swiping !== swiping) { this.swiping = swiping }
        } })
    } else {
      ListItem() { this.rowSurface() }
    }
  }
}

@ComponentV2
export struct TeamProfileIdentity {
  @Param teamId: string = ''
  @Param name: string = ''
  @Param avatar: string = ''
  @Param avatarEditable: boolean = false
  @Event onAvatar: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  private copyGroupId(): void {
    if (!this.teamId) { return }
    pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.teamId))
      .then(() => this.getUIContext().getPromptAction().showToast({ message: $r('app.string.os_copied') })).catch(() => {})
  }
  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: this.ui.direction === Direction.Rtl ? Alignment.BottomStart : Alignment.BottomEnd }) {
        TeamAvatar({ teamId: this.teamId, name: this.name, avatar: this.avatar, avatarSize: 80 })
        if (this.avatarEditable) {
          Stack() { OsIcon({ source: $r('app.media.os_camera'), iconSize: 14, tint: $r('app.color.os_on_control') }) }
            .width(24).height(24).borderRadius(12).backgroundColor($r('app.color.os_control'))
            .hitTestBehavior(HitTestMode.None).focusable(false).accessibilityLevel('no')
        }
      }.width(80).height(80).accessibilityText($r('app.string.os_group_avatar'))
        .onClick(() => this.onAvatar())
      Column({ space: 4 }) {
        Text(this.name).fontSize(24).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
        if (this.teamId) {
          Text($r('app.string.os_search_result_group_id', this.teamId)).fontSize(16).fontColor($r('app.color.os_text_primary'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').textAlign(TextAlign.Start)
            .gesture(LongPressGesture().onAction(() => this.copyGroupId()))
        }
      }.layoutWeight(1).direction(this.ui.direction).alignItems(HorizontalAlign.Start)
    }.direction(this.ui.direction).width('100%').padding({ top: 36, bottom: 12 })
  }
}

@ComponentV2
export struct TeamIntro {
  @Param value: string = ''
  @Local expanded: boolean = false
  @Local overflowing: boolean = false
  @Local collapsedText: string = ''
  private textWidth: number = 0
  @Local ui: OsUiState = OsUiState.shared
  @Monitor('value', 'ui.language') reset(): void { this.expanded = false; this.measureOverflow() }
  private measureOverflow(): void {
    if (this.textWidth <= 0 || !this.value) { this.overflowing = false; return }
    const context = this.getUIContext()
    const full = context.getMeasureUtils().measureTextSize({ textContent: this.value, fontSize: 16, lineHeight: 24, constraintWidth: this.textWidth })
    const collapsed = context.getMeasureUtils().measureTextSize({ textContent: this.value, fontSize: 16, lineHeight: 24, constraintWidth: this.textWidth, maxLines: 3 })
    this.overflowing = Number(full.height) > Number(collapsed.height) + 1
    if (!this.overflowing) { this.collapsedText = this.value; return }
    const more = getContext(this).resourceManager.getStringSync($r('app.string.os_more').id)
    let start = 0
    let end = this.value.length
    while (start < end) {
      const middle = Math.ceil((start + end) / 2)
      const size = context.getMeasureUtils().measureTextSize({ textContent: `${this.value.slice(0, middle).trimEnd()}… ${more}`,
        fontSize: 16, lineHeight: 24, constraintWidth: this.textWidth })
      if (Number(size.height) <= Number(collapsed.height) + 1) { start = middle }
      else { end = middle - 1 }
    }
    if (start > 0 && /[\uD800-\uDBFF]/.test(this.value.charAt(start - 1))) { start-- }
    this.collapsedText = this.value.slice(0, start).trimEnd()
  }
  build() {
    if (this.value.length > 0) {
      Text() {
        Span(this.expanded || !this.overflowing ? this.value : this.collapsedText)
        if (!this.expanded && this.overflowing) {
          Span('… ')
          Span($r('app.string.os_more')).fontColor($r('app.color.os_link')).onClick(() => this.expanded = true)
        }
      }.fontSize(16).lineHeight(24).fontColor($r('app.color.os_profile_sign'))
        .direction(this.ui.direction).textAlign(TextAlign.Start).maxLines(this.expanded ? 10000 : 3)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        .onAreaChange((_old: Area, area: Area) => { this.textWidth = Number(area.width); this.measureOverflow() })
    }
  }
}

@ComponentV2
export struct TeamMemberStrip {
  @Param teamId: string = ''
  @Event onMembers: () => void = () => {}
  @Event onInvite: () => void = () => {}
  @Event onMember: (accountId: string) => void = () => {}
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Computed get preview(): V2NIMTeamMember[] {
    return this.state.members.filter(member => member.teamId === this.teamId && member.inTeam).sort(compareTeamMembers).slice(0, this.state.invites(this.teamId) ? 4 : 5)
  }
  build() {
    Column({ space: 12 }) {
      Row() {
        Text($r('app.string.os_members')).fontSize(20).fontWeight(FontWeight.Medium)
          .lineHeight(28).fontColor($r('app.color.os_text_primary')).layoutWeight(1)
        Text(osMemberCount(getContext(this).resourceManager, this.state.team(this.teamId)?.memberCount ?? 0, this.ui.language))
          .fontSize(14).fontColor($r('app.color.os_text_tertiary'))
        OsIcon({ source: $r('app.media.os_chevron_end'),
          iconSize: 16, tint: $r('app.color.os_text_tertiary') })
      }.width('100%').height(41).direction(this.ui.direction)
        .border({ width: { bottom: 1 }, color: $r('app.color.os_border') }).onClick(() => this.onMembers())
      Grid() {
        if (this.state.invites(this.teamId)) {
          GridItem() {
            Button({ type: ButtonType.Normal }) {
              Column({ space: 7 }) {
                Stack() { OsIcon({ source: $r('app.media.os_plus'), iconSize: 26, tint: $r('app.color.os_text_primary') }) }
                  .width(44).height(44).borderRadius(22).backgroundColor($r('app.color.os_surface'))
                Text($r('app.string.os_team_add')).fontSize(14).lineHeight(20).fontColor($r('app.color.os_text_primary')).maxLines(1)
              }.width('100%').height(72)
            }.id('team-invite-tile').width('100%').height(72).padding(0).backgroundColor(Color.Transparent)
              .accessibilityText($r('app.string.os_add_members')).onClick(() => this.onInvite())
          }
        }
        ForEach(this.preview, (member: V2NIMTeamMember) => {
          GridItem() {
            Button({ type: ButtonType.Normal }) {
              Column({ space: 7 }) {
                OsAvatar({ accountId: member.accountId, name: this.state.avatarName(member.accountId),
                  avatar: this.state.avatar(member.accountId), avatarSize: 44 })
                Text(this.state.name(member.accountId, this.teamId)).fontSize(14).lineHeight(20).fontColor($r('app.color.os_text_primary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').textAlign(TextAlign.Center)
              }.width('100%').height(72)
            }.width('100%').height(72).padding(0).backgroundColor(Color.Transparent).onClick(() => this.onMember(member.accountId))
          }
        }, (member: V2NIMTeamMember) => member.accountId)
      }.columnsTemplate('1fr 1fr 1fr 1fr 1fr').columnsGap(12).height(72).width('100%').direction(this.ui.direction)
    }.width('100%')
  }
}

@ComponentV2
export struct TeamChoiceRow {
  @Param accountId: string = ''
  @Param query: string = ''
  @Param selected: boolean = false
  @Param remove: boolean = false
  @Param locked: boolean = false
  @Event onPress: () => void = () => {}
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Column() {
      Row({ space: 12 }) {
        if (!this.remove) {
          Stack() {
            if (this.selected) { OsIcon({ source: $r('app.media.os_check'), iconSize: 11, tint: $r('app.color.os_on_selection') }) }
          }.width(20).height(20).borderRadius(10)
            .backgroundColor(this.selected ? (this.locked ? $r('app.color.os_selection_disabled') : $r('app.color.os_selection')) : Color.Transparent)
            .border({ width: 1, color: this.selected ? (this.locked ? $r('app.color.os_selection_disabled') : $r('app.color.os_selection')) : $r('app.color.os_selection_border') })
        }
        OsAvatar({ accountId: this.accountId, name: this.state.avatarName(this.accountId), avatar: this.state.avatar(this.accountId), avatarSize: 40 })
        OsSearchName({ name: this.state.name(this.accountId), query: this.query,
          secondaryText: osPersonSearch(this.accountId, this.query, this.state.user(this.accountId), this.state.friend(this.accountId),
            undefined, this.accountId === this.state.currentAccountId).secondaryText }).layoutWeight(1)
        if (this.remove) { OsIcon({ source: $r('app.media.os_close'), iconSize: 18, tint: $r('app.color.os_text_tertiary') }) }
      }.width('100%').height(64).direction(this.ui.direction).padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
        .onClick(() => { if (!this.locked) { this.onPress() } }).accessibilityText(this.state.name(this.accountId)).accessibilityChecked(this.selected)
      Divider().color($r('app.color.os_border')).strokeWidth(0.5)
        .margin({ start: LengthMetrics.vp(this.remove ? 72 : 104), end: LengthMetrics.vp(20) })
    }.width('100%')
  }
}
