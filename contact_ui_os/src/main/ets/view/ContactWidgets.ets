import { LengthMetrics } from '@kit.ArkUI'
import { ContactState } from '../state/ContactState'
import { OsUiState, OsIcon, OsInputClearButton, OsMetrics, OsAvatar, OsTeamAvatar, OsDestinationHeader, OsEmpty, OsSearchName } from '@nimkit-overseas/chat_core_os'

@ComponentV2
export struct ContactHeader {
  @Param title: ResourceStr = ''
  @Param action: ResourceStr = ''
  @Param actionIcon: Resource | undefined = undefined
  @Param showAction: boolean = false
  @Param actionEnabled: boolean = true
  @Param centered: boolean = false
  @Param titleSize: number = 14
  @Param glassAction: boolean = false
  @Param solidAction: boolean = false
  @Event onBack: () => void = () => {}
  @Event onAction: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    OsDestinationHeader({ title: this.title, actionText: this.showAction ? this.action : '',
      actionIcon: this.showAction ? this.actionIcon : undefined,
      centered: this.centered, titleSize: this.titleSize, glassAction: this.glassAction, solidAction: this.solidAction,
      actionEnabled: this.actionEnabled && this.showAction, onBack: () => this.onBack(), onAction: () => this.onAction() })
  }
}

@ComponentV2
export struct ContactPersonRow {
  @Param accountId: string = ''
  @Param name: string = ''
  @Param query: string = ''
  @Param secondaryText: string = ''
  @Param avatar: string = ''
  @Param avatarName: string = ''
  @Param online: boolean = false
  @Param offline: boolean = false
  @Param detail: ResourceStr = ''
  @Param selected: boolean = false
  @Param selectable: boolean = false
  @Event onPress: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Row({ space: 12 }) {
      OsAvatar({ accountId: this.accountId, name: this.avatarName || this.name, avatar: this.avatar, avatarSize: 40,
        online: this.online, offline: this.offline, onlineBorderColor: $r('app.color.os_background') })
      Column({ space: 3 }) {
        OsSearchName({ name: this.name, query: this.query, secondaryText: this.secondaryText, fontSize: OsMetrics.bodyFont })
        if (this.detail !== '' && !this.secondaryText) {
          Text(this.detail).fontSize(OsMetrics.captionFont).fontColor($r('app.color.os_text_tertiary'))
            .direction(this.ui.direction).textAlign(TextAlign.Start)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
      }.direction(this.ui.direction).layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.selectable) {
        Checkbox().select(this.selected).selectedColor($r('app.color.os_selection'))
          .unselectedColor($r('app.color.os_selection_border'))
          .hitTestBehavior(HitTestMode.None)
      }
    }.direction(this.ui.direction).height(OsMetrics.rowHeight).width('100%')
    .padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(28) })
    .onClick(() => this.onPress())
  }
}

@ComponentV2
export struct ContactField {
  @Local ui: OsUiState = OsUiState.shared
  @Param title: ResourceStr = ''
  @Param value: string = ''
  @Param multiline: boolean = false
  @Param maxLength: number = 255
  @Param inputType: InputType = InputType.Normal
  @Event onChange: (value: string) => void = () => {}
  build() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Text(this.title).fontSize(14).fontColor($r('app.color.os_text_primary')).layoutWeight(1)
          .direction(this.ui.direction).textAlign(TextAlign.Start)
        Text(`${this.value.length}/${this.maxLength}`).fontSize(12).fontColor($r('app.color.os_text_tertiary'))
          .direction(Direction.Ltr)
      }.width('100%').direction(this.ui.direction)
      Row({ space: 4 }) {
        if (this.multiline) {
          TextArea({ text: this.value, placeholder: this.title }).layoutWeight(1).height(168)
            .fontSize(14).fontColor($r('app.color.os_text_primary')).backgroundColor(Color.Transparent)
            .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(4), top: LengthMetrics.vp(16), bottom: LengthMetrics.vp(16) })
            .maxLength(this.maxLength).onChange((value: string) => this.onChange(value))
        } else {
          TextInput({ text: this.value, placeholder: this.title }).layoutWeight(1).height(48)
            .type(this.inputType).fontSize(14).fontColor($r('app.color.os_text_primary')).backgroundColor(Color.Transparent)
            .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(4) }).maxLength(this.maxLength)
            .onChange((value: string) => this.onChange(value))
        }
        OsInputClearButton({ active: this.value.length > 0, onClear: () => this.onChange('') })
          .margin({ top: LengthMetrics.vp(this.multiline ? 10 : 0), end: LengthMetrics.vp(6) })
      }.width('100%').direction(this.ui.direction)
        .alignItems(this.multiline ? VerticalAlign.Top : VerticalAlign.Center)
        .backgroundColor($r('app.color.os_surface')).borderRadius(20)
        .border({ width: 0.5, color: $r('app.color.os_border') }).clip(true)
    }.direction(this.ui.direction).width('100%').alignItems(HorizontalAlign.Start)
      .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16), top: LengthMetrics.vp(20), bottom: LengthMetrics.vp(12) })
  }
}

@ComponentV2
export struct ContactPrimaryButton {
  @Param title: ResourceStr = ''
  @Param buttonEnabled: boolean = true
  @Param destructive: boolean = false
  @Param blue: boolean = false
  @Event onPress: () => void = () => {}
  build() {
    Button({ type: ButtonType.Normal }) {
      Text(this.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.blue ? $r('app.color.os_on_bubble_outgoing') : $r('app.color.os_on_control'))
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
    }.width('100%').height(44).borderRadius(22)
      .backgroundColor(this.destructive ? $r('app.color.os_danger') : this.blue ? $r('app.color.os_link') : $r('app.color.os_control'))
      .enabled(this.buttonEnabled).onClick(() => this.onPress())
  }
}

@ComponentV2
export struct ContactActionPill {
  @Param title: ResourceStr = ''
  @Param primary: boolean = false
  @Param blue: boolean = false
  @Param compact: boolean = false
  @Param buttonEnabled: boolean = true
  @Event onPress: () => void = () => {}
  build() {
    Button(this.title).fontSize(14).height(this.compact ? 32 : 36).borderRadius(this.compact ? 16 : 18)
      .padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
      .backgroundColor(this.blue ? $r('app.color.os_link') : this.primary ? $r('app.color.os_control') : $r('app.color.os_surface'))
      .fontColor(this.blue || this.primary ? $r('app.color.os_on_control') : $r('app.color.os_text_primary'))
      .enabled(this.buttonEnabled).onClick(() => this.onPress())
  }
}

/** 辅助页独立身份区，头像上传、打开资料等能力只由调用方接线。 */
@ComponentV2
export struct ContactIdentity {
  @Param accountId: string = ''
  @Param name: ResourceStr = ''
  @Param avatarName: string = ''
  @Param avatar: string = ''
  @Param teamAvatar: boolean = false
  @Param detail: ResourceStr = ''
  @Param avatarSize: number = 80
  @Param interactive: boolean = false
  @Param copyDetail: boolean = false
  @Event onPress: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  private avatarLabel(): string {
    const name = this.name
    return this.avatarName || (typeof name === 'string' ? name : '')
  }
  private detailLabel(): string {
    const detail = this.detail
    return typeof detail === 'string' ? detail : getContext(this).resourceManager.getStringSync(detail.id)
  }
  build() {
    Row({ space: 16 }) {
      if (this.interactive) {
        Button({ type: ButtonType.Circle }) {
          OsAvatar({ accountId: this.accountId, name: this.avatarLabel(), avatar: this.avatar, avatarSize: this.avatarSize })
        }.width(this.avatarSize).height(this.avatarSize).padding(0).backgroundColor(Color.Transparent)
          .accessibilityText(this.detailLabel()).onClick(() => this.onPress())
      } else if (this.teamAvatar) {
        OsTeamAvatar({ teamId: this.accountId, name: this.avatarLabel(), avatar: this.avatar, avatarSize: this.avatarSize })
      } else {
        OsAvatar({ accountId: this.accountId, name: this.avatarLabel(), avatar: this.avatar, avatarSize: this.avatarSize })
      }
      Column({ space: 6 }) {
        Text(this.name).fontSize(26).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
          .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.detail).fontSize(14).fontColor($r('app.color.os_text_secondary'))
          .direction(this.ui.direction).textAlign(TextAlign.Start).width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .copyOption(this.copyDetail ? CopyOptions.LocalDevice : CopyOptions.None)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.direction(this.ui.direction).width('100%').padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16), top: LengthMetrics.vp(24), bottom: LengthMetrics.vp(24) })
  }
}

/** 原生资料的有值只读行，不显示可编辑箭头。 */
@ComponentV2
export struct ContactReadOnlyRow {
  @Local ui: OsUiState = OsUiState.shared
  @Param title: ResourceStr = ''
  @Param value: ResourceStr = ''
  @Param contentInset: number = 16
  build() {
    Column() {
      Row({ space: 16 }) {
        Text(this.title).fontSize(14).fontColor($r('app.color.os_text_primary')).layoutWeight(1)
          .direction(this.ui.direction).textAlign(TextAlign.Start)
        Text(this.value).fontSize(12).fontColor($r('app.color.os_text_secondary')).maxLines(2)
          .direction(this.ui.direction).textAlign(TextAlign.End)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '65%' })
      }.direction(this.ui.direction).width('100%').height(56)
      Divider().color($r('app.color.os_border')).strokeWidth(0.5)
    }.width('100%').padding({ start: LengthMetrics.vp(this.contentInset), end: LengthMetrics.vp(this.contentInset) })
  }
}

/** 资料页的轻量分区，行内统计与操作不依赖表单页面的全局样式。 */
@ComponentV2
export struct ContactSectionTitle {
  @Param title: ResourceStr = ''
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Column() {
      Text(this.title).fontSize(20).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.os_text_primary')).width('100%').lineHeight(28).margin({ bottom: 4 })
        .direction(this.ui.direction).textAlign(TextAlign.Start)
      Divider().color($r('app.color.os_border')).strokeWidth(1)
    }.direction(this.ui.direction).width('100%').height(49).padding({ top: 8, bottom: 8 })
  }
}

@ComponentV2
export struct ContactContentRow {
  @Param title: ResourceStr = ''
  @Param detail: ResourceStr = ''
  @Param interactive: boolean = true
  @Param destructive: boolean = false
  @Event onPress: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  @Builder private content() {
    Row({ space: 8 }) {
      Text(this.title).fontSize(OsMetrics.bodyFont)
        .fontColor(this.destructive ? $r('app.color.os_danger') : $r('app.color.os_text_primary'))
        .direction(this.ui.direction).textAlign(TextAlign.Start)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      if (this.detail !== '') {
        Text(this.detail).fontSize(OsMetrics.detailFont).fontColor($r('app.color.os_contact_index'))
          .direction(this.ui.direction).textAlign(TextAlign.End)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '52%' })
      }
      if (this.interactive) {
        OsIcon({ source: $r('app.media.os_contact_content_chevron_end'), iconSize: 16, tint: $r('app.color.os_text_secondary') })
      }
    }.direction(this.ui.direction).width('100%').height(56)
  }
  build() {
    if (this.interactive) {
      Button({ type: ButtonType.Normal }) {
        this.content()
      }.width('100%').height(56).padding(0).borderRadius(0).backgroundColor(Color.Transparent)
        .onClick(() => this.onPress())
    } else {
      this.content()
    }
  }
}

/** 统计只能来自完成的本地原生消息查询；未查询时留空，不制造零值。 */
@ComponentV2
export struct ContactSharedContent {
  @Param showTitle: boolean = true
  @Param conversationId: string = ''
  @Event onMedia: () => void = () => {}
  @Event onDocuments: () => void = () => {}
  @Local state: ContactState = ContactState.shared
  @Local ui: OsUiState = OsUiState.shared
  private loadingDetail(): ResourceStr {
    if (this.state.sharedLoading.has(this.conversationId)) { return $r('app.string.os_loading') }
    if (this.state.sharedFailed.has(this.conversationId)) { return $r('app.string.os_load_failed') }
    return ''
  }
  build() {
    Column() {
      if (this.showTitle) { ContactSectionTitle({ title: $r('app.string.os_shared_content') }) }
      ContactContentRow({ title: $r('app.string.os_media'), detail: this.loadingDetail(), onPress: () => this.onMedia() })
      ContactContentRow({ title: $r('app.string.os_documents'), detail: this.loadingDetail(), onPress: () => this.onDocuments() })
    }.direction(this.ui.direction).width('100%')
  }
}

/** 查询失败与成功空列表使用不同反馈，重试由页面调用原有加载方法。 */
@ComponentV2
export struct ContactListEmpty {
  @Param title: ResourceStr = ''
  @Param loading: boolean = false
  @Param failed: boolean = false
  @Event onRetry: () => void = () => {}
  build() {
    OsEmpty({ title: this.failed ? $r('app.string.os_load_failed') : this.title,
      loading: this.loading, retry: this.failed, onRetry: () => this.onRetry() })
  }
}
