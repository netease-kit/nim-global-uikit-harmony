import { notificationManager } from '@kit.NotificationKit'
import { common } from '@kit.AbilityKit'
import { promptAction, LengthMetrics } from '@kit.ArkUI'
import { IM_SDK_VERSION } from '@nimsdk/base'
import { OsUiState, OsAppearance, OsLanguage, OS_LANGUAGE_ORDER, OsAvatar, OsMetrics,
  OsPageHeader, OsDestinationHeader, OsIcon, OsEmpty, RouteNames } from '@nimkit-overseas/chat_core_os'
import { ContactState } from '@nimkit-overseas/contact_ui_os'
import { SessionState } from '../auth/SessionState'
import { NotificationSettings } from '../state/NotificationSettings'
import { AppConfig } from '../config/AppConfig'
import { SettingsSection, SettingsLink, SettingsChoice, SettingsSwitch } from '../view/SettingsWidgets'

function languageName(language: OsLanguage): Resource {
  if (language === OsLanguage.Arabic) { return $r('app.string.os_language_arabic') }
  if (language === OsLanguage.Chinese) { return $r('app.string.os_language_chinese') }
  return $r('app.string.os_language_english')
}

@ComponentV2
export struct SettingsPage {
  @Require @Param pathStack: NavPathStack
  @Local ui: OsUiState = OsUiState.shared
  @Local session: SessionState = SessionState.shared
  @Local contacts: ContactState = ContactState.shared

  aboutToAppear(): void { this.contacts.onLoadProfile(this.session.accountId) }
  private open(route: string): void { this.pathStack.pushPath({ name: route }) }
  private async logout(): Promise<void> {
    try { await this.session.logout(getContext(this) as common.Context); this.pathStack.clear() }
    catch (_) { promptAction.showToast({ message: $r('app.string.os_logout_failed') }) }
  }
  private confirmLogout(): void {
    this.getUIContext().showAlertDialog({ title: $r('app.string.os_confirm_logout'), message: '',
      primaryButton: { value: $r('app.string.os_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.os_log_out'), fontColor: $r('app.color.os_danger'),
        action: () => { this.logout() } } })
  }

  @Builder private profile() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 16 }) {
        OsAvatar({ accountId: this.session.accountId, name: this.contacts.avatarName(this.session.accountId),
          avatar: this.contacts.avatar(this.session.accountId), avatarSize: 64 })
        Column({ space: 6 }) {
          Text(this.contacts.name(this.session.accountId)).fontSize(24).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.os_text_primary')).direction(this.ui.direction).textAlign(TextAlign.Start).width('100%')
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text($r('app.string.os_app_name')).fontSize(12).fontColor($r('app.color.os_text_tertiary'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        OsIcon({ source: $r('app.media.os_chevron_end'), iconSize: 18, tint: $r('app.color.os_text_tertiary') })
      }.width('100%').direction(this.ui.direction)
    }.width('100%').padding(16).constraintSize({ minHeight: 112 }).borderRadius(0)
      .backgroundColor(Color.Transparent).onClick(() => this.open(RouteNames.MINE_INFO))
  }

  @Builder private preferences() {
    SettingsSection() {
      SettingsLink({ title: $r('app.string.os_saved_items'), source: $r('app.media.os_favorite'),
        onPress: () => this.open(RouteNames.SAVED_ITEMS) })
      SettingsLink({ title: $r('app.string.os_notifications'), source: $r('app.media.os_notification'),
        onPress: () => this.open(RouteNames.NOTIFICATIONS) })
      SettingsLink({ title: $r('app.string.os_appearance'), source: $r('app.media.os_appearance'),
        detail: this.ui.appearance === OsAppearance.Dark ? $r('app.string.os_dark') : $r('app.string.os_light'),
        onPress: () => this.open(RouteNames.APPEARANCE) })
      SettingsLink({ title: $r('app.string.os_language'), detail: languageName(this.ui.language), source: $r('app.media.os_language'),
        onPress: () => this.open(RouteNames.LANGUAGE) })
      SettingsLink({ title: $r('app.string.os_about'), source: $r('app.media.os_info'),
        onPress: () => this.open(RouteNames.ABOUT) })
    }
  }

  build() {
    Column() {
      OsPageHeader({ title: $r('app.string.os_settings'), showAction: false })
      Scroll() {
        Column({ space: 24 }) {
          this.profile()
          this.preferences()
          SettingsSection() {
            SettingsLink({ title: $r('app.string.os_log_out'), source: $r('app.media.os_logout'),
              destructive: true, linkEnabled: !this.session.busy, onPress: () => this.confirmLogout() })
          }
        }.width('100%').padding({ bottom: OsMetrics.contentBottom })
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
    }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
  }
}

@ComponentV2
export struct AppearancePage {
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local ui: OsUiState = OsUiState.shared
  build() {
    NavDestination() {
      Column() {
        OsDestinationHeader({ title: $r('app.string.os_appearance'), onBack: () => this.pathStack.pop() })
        Scroll() {
          SettingsSection() {
            SettingsChoice({ title: $r('app.string.os_light'), group: 'appearance', value: OsAppearance.Light,
              selected: this.ui.appearance === OsAppearance.Light, onChoose: () => this.ui.setAppearance(OsAppearance.Light) })
            SettingsChoice({ title: $r('app.string.os_dark'), group: 'appearance', value: OsAppearance.Dark,
              selected: this.ui.appearance === OsAppearance.Dark, onChoose: () => this.ui.setAppearance(OsAppearance.Dark) })
          }
        }.width('100%').layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
      }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => { this.pathStack = context.pathStack })
  }
}

@ComponentV2
export struct LanguagePage {
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local ui: OsUiState = OsUiState.shared
  private nextTestDirection(): void {
    this.ui.directionOverride = this.ui.directionOverride === 'auto' ? 'rtl' : this.ui.directionOverride === 'rtl' ? 'ltr' : 'auto'
  }
  build() {
    NavDestination() {
      Column() {
        OsDestinationHeader({ title: $r('app.string.os_language'), onBack: () => this.pathStack.pop() })
        Scroll() {
          Column({ space: 24 }) {
            SettingsSection() {
              ForEach(OS_LANGUAGE_ORDER, (language: OsLanguage) => {
                SettingsChoice({ title: languageName(language), group: 'language', value: language,
                  selected: language === this.ui.language, onChoose: () => this.ui.setLanguage(language) })
              }, (language: OsLanguage): string => language)
            }
            if (AppConfig.debugDirectionControl) {
              SettingsSection() {
                SettingsLink({ title: $r('app.string.os_switch_direction'), detail: this.ui.directionOverride,
                  source: $r('app.media.os_language'), onPress: () => this.nextTestDirection() })
              }
            }
          }.width('100%').padding({ top: 8, bottom: 24 })
        }.width('100%').layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
      }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => { this.pathStack = context.pathStack })
  }
}

@ComponentV2
export struct NotificationsPage {
  private visible: boolean = true
  private async systemSettings(): Promise<void> {
    try { await notificationManager.openNotificationSettings(getContext(this) as common.UIAbilityContext) }
    catch (_) { if (this.visible) { promptAction.showToast({ message: $r('app.string.os_msg_action_failed') }) } }
  }
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local ui: OsUiState = OsUiState.shared
  @Local state: NotificationSettings = NotificationSettings.shared
  aboutToAppear(): void { this.state.load(getContext(this) as common.Context) }
  @Builder private controls() {
    SettingsSection() {
      SettingsSwitch({ title: $r('app.string.os_notify_messages'), value: this.state.enabled, switchEnabled: this.state.loaded, blocked: this.state.busy,
        onChange: (value: boolean) => { this.state.change('enabled', value) } })
      SettingsSwitch({ title: $r('app.string.os_notify_preview'), value: this.state.preview, switchEnabled: this.state.loaded, blocked: this.state.busy,
        onChange: (value: boolean) => { this.state.change('preview', value) } })
      SettingsSwitch({ title: $r('app.string.os_notify_sound'), value: this.state.sound, switchEnabled: this.state.loaded, blocked: this.state.busy,
        onChange: (value: boolean) => { this.state.change('sound', value) } })
      SettingsSwitch({ title: $r('app.string.os_notify_vibrate'), value: this.state.vibration, switchEnabled: this.state.loaded, blocked: this.state.busy,
        onChange: (value: boolean) => { this.state.change('vibration', value) } })
    }
  }
  build() {
    NavDestination() {
      Column() {
        OsDestinationHeader({ title: $r('app.string.os_notifications'), onBack: () => this.pathStack.pop() })
        Scroll() {
          Column({ space: 16 }) {
            this.controls()
            SettingsLink({ title: $r('app.string.os_notify_system_settings'), source: $r('app.media.os_notification'),
              onPress: () => this.systemSettings() })
            if (this.state.failed) {
              OsEmpty({ title: $r('app.string.os_load_failed'), retry: true,
                onRetry: () => { this.state.load(getContext(this) as common.Context) } }).height(160)
            }
          }.width('100%').padding({ top: 8, bottom: 24 })
        }.width('100%').layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
      }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => { this.pathStack = context.pathStack })
      .onShown(() => { this.visible = true }).onHidden(() => { this.visible = false })
  }
}

@ComponentV2
export struct AboutPage {
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local ui: OsUiState = OsUiState.shared
  @Builder private version(title: Resource, value: string) {
    Row({ space: 16 }) {
      Text(title).fontSize(14).fontColor($r('app.color.os_text_primary')).layoutWeight(1).textAlign(TextAlign.Start)
      Text(value).fontSize(12).fontColor($r('app.color.os_text_tertiary')).direction(Direction.Ltr)
    }.height(56).width('100%').padding({ start: LengthMetrics.vp(16), end: LengthMetrics.vp(16) })
      .border({ width: { bottom: 0.5 }, color: $r('app.color.os_border') })
  }
  build() {
    NavDestination() {
      Column() {
        OsDestinationHeader({ title: $r('app.string.os_about'), onBack: () => this.pathStack.pop() })
        Scroll() {
          Column({ space: 32 }) {
            Column({ space: 16 }) {
              Image($r('app.media.os_brand_logo')).width(96).height(80).objectFit(ImageFit.Contain).draggable(false)
              Text($r('app.string.os_app_name')).fontSize(26).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary'))
            }.width('100%').padding({ top: 40, bottom: 16 })
            SettingsSection() {
              this.version($r('app.string.os_uikit_version'), '1.0.0')
              this.version($r('app.string.os_sdk_version'), IM_SDK_VERSION)
              SettingsLink({ title: $r('app.string.os_about'), source: $r('app.media.os_info'),
                onPress: () => this.pathStack.pushPath({ name: RouteNames.ABOUT_WEB }) })
            }
          }.width('100%').padding({ bottom: 32 })
        }.width('100%').layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
      }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).onReady((context: NavDestinationContext) => { this.pathStack = context.pathStack })
  }
}

@Builder
export function AppearanceBuilder() { AppearancePage() }
@Builder
export function LanguageBuilder() { LanguagePage() }
@Builder
export function NotificationsBuilder() { NotificationsPage() }
@Builder
export function AboutBuilder() { AboutPage() }
