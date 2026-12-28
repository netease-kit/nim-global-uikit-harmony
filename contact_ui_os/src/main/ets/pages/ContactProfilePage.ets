import { LengthMetrics } from '@kit.ArkUI'
import { pasteboard } from '@kit.BasicServicesKit'
import { ChatCore, ChatRouteParams, OsAvatar, OsCapabilities, OsGlassButton, OsIcon, OsMetrics,
  OsProfileChrome, OsProfileBackground, OsUiState, OsWindowSurface, OsWindowSurfaceKind, RouteNames } from '@nimkit-overseas/chat_core_os'
import { ProfilePinCount } from '../view/ProfilePinCount'
import { ContactRouteParams, ContactState } from '../state/ContactState'
import { resolveContactOnline } from '../view/ContactPresence'
import { openProfileChat } from '../view/ProfileNavigation'
import { ContactContentRow, ContactPrimaryButton, ContactReadOnlyRow, ContactSharedContent } from '../view/ContactWidgets'

/** 名片只投影原生资料/关系；公开身份与好友私有内容在同一处切换。 */
@ComponentV2
export struct ContactProfilePage {
  @Local pins: ProfilePinCount = new ProfilePinCount()
  private surfaceId: number = OsWindowSurface.allocate()
  private scroller: Scroller = new Scroller()
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local accountId: string = ''
  @Local showMenu: boolean = false
  @Local compactHeader: boolean = false
  @Local blockSheetOpen: boolean = false
  @Local blockName: string = ''
  @Local unblock: boolean = false
  private blockTarget: string = ''
  private blockLogin: string = ''
  private sharedAccount: string = ''
  @Computed get isFriend(): boolean { return this.state.friends.some(friend => friend.accountId === this.accountId) }

  private open(route: string): void {
    if (!this.isFriend) { return }
    const conversationId = ChatCore.sdk.conversationIdUtil.p2pConversationId(this.accountId)
    if (route === RouteNames.CHAT) { openProfileChat(this.pathStack, conversationId); return }
    this.pathStack.pushPathByName(route, new ChatRouteParams(conversationId))
  }
  private confirmDelete(): void {
    if (!this.isFriend) { return }
    this.getUIContext().showAlertDialog({ title: $r('app.string.os_delete_friend'), message: $r('app.string.os_delete_friend_confirm'),
      primaryButton: { value: $r('app.string.os_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.os_delete'), fontColor: $r('app.color.os_danger'), action: () => this.state.onDeleteFriend(this.accountId) } })
  }
  private confirmBlock(): void {
    if (!this.isFriend || this.blockSheetOpen) { return }
    if (this.state.blockedAccountIds.includes(this.accountId)) {
      this.state.onSetBlocked(this.accountId, false)
      return
    }
    this.blockTarget = this.accountId; this.blockLogin = this.state.currentAccountId
    this.blockName = this.state.name(this.accountId)
    this.unblock = false
    this.blockSheetOpen = true
  }
  private cancelBlock(): void { this.blockSheetOpen = false; this.blockTarget = '' }
  private performBlock(): void {
    const target = this.blockTarget
    if (!this.blockSheetOpen || !target || target !== this.accountId || this.blockLogin !== this.state.currentAccountId || !this.isFriend) { this.cancelBlock(); return }
    const blocked = !this.unblock
    this.cancelBlock()
    this.state.onSetBlocked(target, blocked)
  }
  private mobile(): string {
    return (this.state.user(this.accountId)?.mobile ?? '').trim()
  }
  private genderLabel(): ResourceStr {
    const gender = this.state.user(this.accountId)?.gender
    if (gender === undefined) { return '' }
    if (gender === 1) { return $r('app.string.os_gender_male') }
    if (gender === 2) { return $r('app.string.os_gender_female') }
    return $r('app.string.os_gender_other')
  }
  private copyPhone(): void {
    const mobile = this.mobile()
    if (mobile) { pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, mobile)).catch(() => {}) }
  }
  @Monitor('state.friends', 'accountId')
  private relationshipChanged(): void {
    if (!this.isFriend) { this.pins.hide(); this.showMenu = false; this.cancelBlock(); this.sharedAccount = ''; return }
    this.pins.show(ChatCore.sdk.conversationIdUtil.p2pConversationId(this.accountId))
    if (this.sharedAccount !== this.accountId) {
      this.sharedAccount = this.accountId
      this.state.loadSharedContent(ChatCore.sdk.conversationIdUtil.p2pConversationId(this.accountId), this.accountId)
    }
  }
  @Monitor('blockSheetOpen')
  private updateMask(): void {
    OsWindowSurface.shared.mask(this.surfaceId, this.blockSheetOpen ? $r('app.color.os_conversation_delete_mask') : undefined)
  }
  @Builder private moreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.os_remark') }).onClick(() => {
        this.showMenu = false
        this.pathStack.pushPathByName(RouteNames.EDIT_USER, new ContactRouteParams(this.accountId, '', 'alias'))
      })
      MenuItem({ content: $r('app.string.os_delete_friend') }).contentFontColor($r('app.color.os_danger'))
        .onClick(() => { this.showMenu = false; this.confirmDelete() })
    }
  }
  @Builder private header() {
    Row({ space: 8 }) {
      OsGlassButton({ source: $r('app.media.os_chat_back'),
        label: $r('app.string.os_back'), onPress: () => this.pathStack.pop() })
      if (this.compactHeader) {
        Row({ space: 8 }) {
          OsAvatar({ accountId: this.accountId, name: this.state.avatarName(this.accountId), avatar: this.state.avatar(this.accountId), avatarSize: 32,
            online: this.isFriend && resolveContactOnline(this.state.userStatuses, this.accountId) === true,
            offline: this.isFriend && resolveContactOnline(this.state.userStatuses, this.accountId) === false })
          Text(this.state.name(this.accountId)).fontSize(15).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.os_text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Start).layoutWeight(1)
        }.id('contact-compact-identity').direction(this.ui.direction).layoutWeight(1)
          .transition(TransitionEffect.OPACITY)
      } else { Blank().layoutWeight(1) }
      if (this.isFriend) {
        OsGlassButton({ source: $r('app.media.os_chat_more'), label: $r('app.string.os_more'), onPress: () => this.showMenu = !this.showMenu })
          .bindMenu(this.showMenu, this.moreMenu, {
            placement: this.ui.direction === Direction.Rtl ? Placement.BottomLeft : Placement.BottomRight,
            offset: { x: 0, y: 2 }, backgroundColor: $r('app.color.os_background'), borderRadius: 20,
            onDisappear: () => this.showMenu = false })
      }
    }.direction(this.ui.direction).height(60).width('100%')
      .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
  }
  @Builder private identity() {
    Row({ space: 12 }) {
      OsAvatar({ accountId: this.accountId, name: this.state.avatarName(this.accountId), avatar: this.state.avatar(this.accountId), avatarSize: 80,
        online: this.isFriend && resolveContactOnline(this.state.userStatuses, this.accountId) === true,
        offline: this.isFriend && resolveContactOnline(this.state.userStatuses, this.accountId) === false,
        onlineBorderColor: $r('app.color.os_background') })
      Column({ space: 4 }) {
        Text(this.state.name(this.accountId)).fontSize(OsMetrics.profileNameFont).fontWeight(FontWeight.Medium).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.os_text_primary'))
          .width('100%').textAlign(TextAlign.Start)
        if (this.mobile()) {
          Text(this.mobile()).fontSize(16).fontColor($r('app.color.os_text_primary')).width('100%').textAlign(TextAlign.Start)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).onClick(() => this.copyPhone())
        }
      }.direction(this.ui.direction).layoutWeight(1)
    }.id('contact-profile-identity').width('100%').direction(this.ui.direction)
      .padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8), top: LengthMetrics.vp(24), bottom: LengthMetrics.vp(16) })
  }
  @Builder private action(title: Resource, icon: Resource, route: string) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 6 }) {
        OsIcon({ source: icon, iconSize: 24, tint: $r('app.color.os_text_primary') })
        Text(title).fontSize(12).lineHeight(16).fontColor($r('app.color.os_text_primary')).maxLines(1)
      }.justifyContent(FlexAlign.Center).width('100%').height(64)
    }.layoutWeight(1).height(64).padding(0).borderRadius(20).backgroundColor($r('app.color.os_background'))
      .onClick(() => this.open(route))
  }
  @Builder private call(title: Resource, video: boolean) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 6 }) {
        OsIcon({ source: video ? $r('app.media.os_contact_action_video') : $r('app.media.os_contact_action_audio'), iconSize: 24 })
        Text(title).fontSize(12).lineHeight(16).fontColor($r('app.color.os_text_primary')).maxLines(1)
      }.justifyContent(FlexAlign.Center).width('100%').height(64)
    }.layoutWeight(1).height(64).padding(0).borderRadius(20).backgroundColor($r('app.color.os_background'))
      .onClick(() => { if (this.isFriend && OsCapabilities.callsEnabled) { OsCapabilities.onCall?.(this.accountId, video) } })
  }
  @Builder private cardTitle(title: Resource) {
    Text(title).fontSize(16).fontWeight(FontWeight.Medium).height(44).width('100%').textAlign(TextAlign.Start)
      .fontColor($r('app.color.os_text_primary'))
    Divider().strokeWidth(0.5).color($r('app.color.os_border'))
  }
  @Builder private privateInformation() {
    Column() {
      this.cardTitle($r('app.string.os_profile_basic_information'))
      ContactReadOnlyRow({ title: $r('app.string.os_account_id'), value: this.accountId, contentInset: 0 })
      ContactReadOnlyRow({ title: $r('app.string.os_gender'), value: this.genderLabel(), contentInset: 0 })
      ContactReadOnlyRow({ title: $r('app.string.os_birthday'), value: this.state.user(this.accountId)?.birthday ?? '', contentInset: 0 })
      ContactReadOnlyRow({ title: $r('app.string.os_email'), value: this.state.user(this.accountId)?.email ?? '', contentInset: 0 })
    }.width('100%').padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(4), bottom: LengthMetrics.vp(8) })
      .borderRadius(20).backgroundColor($r('app.color.os_background'))
    Column() {
      this.cardTitle($r('app.string.os_profile_more_action'))
      ContactSharedContent({ showTitle: false, conversationId: ChatCore.sdk.conversationIdUtil.p2pConversationId(this.accountId),
        onMedia: () => this.open(RouteNames.SHARED_MEDIA), onDocuments: () => this.open(RouteNames.SHARED_FILES) })
      ContactContentRow({ title: $r('app.string.os_profile_pinned_messages'),
        onPress: () => this.open(RouteNames.MESSAGE_PINS) })
    }.width('100%').padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(4), bottom: LengthMetrics.vp(8) })
      .borderRadius(20).backgroundColor($r('app.color.os_background'))
    Button(this.state.blockedAccountIds.includes(this.accountId) ? $r('app.string.os_unblock') : $r('app.string.os_block_contact', this.state.name(this.accountId)))
      .id('contact-block-entry').height(64).width('100%').borderRadius(20).backgroundColor($r('app.color.os_background'))
      .fontSize(14).fontColor($r('app.color.os_danger')).onClick(() => this.confirmBlock())
  }
  @Builder private blockSheet() {
    Column({ space: 16 }) {
      OsAvatar({ accountId: this.accountId, name: this.state.avatarName(this.accountId), avatar: this.state.avatar(this.accountId), avatarSize: 80 })
      Text(this.unblock ? $r('app.string.os_unblock_confirm') : $r('app.string.os_profile_block_person', this.blockName))
        .fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary')).textAlign(TextAlign.Center).width('100%')
      Button(this.unblock ? $r('app.string.os_unblock') : $r('app.string.os_block')).id('profile-block-confirm')
        .height(40).width('100%').fontSize(16).fontColor($r('app.color.os_danger')).backgroundColor($r('app.color.os_surface'))
        .onClick(() => this.performBlock())
      Button($r('app.string.os_cancel')).id('profile-block-cancel').height(40).width('100%').fontSize(16)
        .fontColor($r('app.color.os_text_primary')).backgroundColor($r('app.color.os_surface')).onClick(() => this.cancelBlock())
    }.direction(this.ui.direction).width('100%').padding({ top: LengthMetrics.vp(32), bottom: LengthMetrics.vp(24),
      start: LengthMetrics.vp(20), end: LengthMetrics.vp(20) })
  }
  build() {
    NavDestination() {
      RelativeContainer() {
        OsProfileBackground({ scrolling: true, scrollOffset: 0, surfaceColor: $r('app.color.os_surface') })
          .id('contact-profile-background').width('100%').height('100%')
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        Column() {
          Scroll(this.scroller) {
            Column({ space: 12 }) {
              this.identity()
              if (this.state.user(this.accountId)?.sign) {
                Text(this.state.user(this.accountId)?.sign ?? '').fontSize(16).lineHeight(24).fontColor($r('app.color.os_profile_sign'))
                  .width('100%').textAlign(TextAlign.Start).padding({ start: LengthMetrics.vp(8), end: LengthMetrics.vp(8), bottom: LengthMetrics.vp(8) })
              }
              if (this.isFriend) {
                Row({ space: 8 }) {
                  this.action($r('app.string.os_message'), $r('app.media.os_contact_action_message'), RouteNames.CHAT)
                  if (OsCapabilities.callsEnabled) { this.call($r('app.string.os_video'), true); this.call($r('app.string.os_audio'), false) }
                  this.action($r('app.string.os_search'), $r('app.media.os_contact_action_search'), RouteNames.MESSAGE_SEARCH)
                }.width('100%').direction(this.ui.direction)
                this.privateInformation()
              }
            }.direction(this.ui.direction).width('100%').padding({ start: LengthMetrics.vp(12), end: LengthMetrics.vp(12), top: LengthMetrics.vp(60), bottom: LengthMetrics.vp(this.isFriend ? 40 : 104) })
          }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off).onDidScroll(() => {
            const compact = this.scroller.currentOffset().yOffset > 104
            if (compact !== this.compactHeader) { this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseInOut }, () => this.compactHeader = compact) }
          })

        }.id('contact-profile-body').width('100%').height('100%').direction(this.ui.direction)
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        OsProfileChrome().id('contact-profile-chrome').width('100%').height('100%').hitTestBehavior(HitTestMode.None)
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        Column() { this.header() }.id('contact-profile-navigation').width('100%').height(60)
          .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, top: { anchor: '__container__', align: VerticalAlign.Top } })
        if (!this.isFriend && this.accountId !== this.state.currentAccountId) {
            Row() {
              ContactPrimaryButton({ title: $r('app.string.os_add_friend'), blue: true, buttonEnabled: !this.state.busy && !!this.accountId,
                onPress: () => this.state.onApplyFriend(this.accountId) })
            }.id('contact-profile-add-friend').width('100%')
              .alignRules({ start: { anchor: '__container__', align: HorizontalAlign.Start }, bottom: { anchor: '__container__', align: VerticalAlign.Bottom } }).padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(16) })
          }
      }.width('100%').height('100%').backgroundColor($r('app.color.os_surface'))
        .bindSheet(this.blockSheetOpen, this.blockSheet, { height: SheetSize.FIT_CONTENT, preferType: SheetType.BOTTOM,
          dragBar: false, showClose: false, radius: { topLeft: 20, topRight: 20 },
          backgroundColor: $r('app.color.os_background'), maskColor: $r('app.color.os_conversation_delete_mask'), onDisappear: () => this.cancelBlock() })
    }.hideTitleBar(true).backgroundColor($r('app.color.os_surface'))
      .onReady(context => { this.pathStack = context.pathStack; this.accountId = (context.pathInfo.param as ContactRouteParams)?.accountId ?? ''; this.state.onLoadProfile(this.accountId) })
      .onWillShow(() => { OsWindowSurface.shared.show(this.surfaceId, OsWindowSurfaceKind.Profile, $r('app.color.os_surface'), true, 0); this.relationshipChanged() })
      .onHidden(() => { this.pins.hide(); this.cancelBlock(); OsWindowSurface.shared.hide(this.surfaceId) })
  }
}
