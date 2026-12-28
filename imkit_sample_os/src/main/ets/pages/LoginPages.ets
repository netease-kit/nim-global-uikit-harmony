import { common } from '@kit.AbilityKit'
import { LengthMetrics, promptAction } from '@kit.ArkUI'
import { OsUiState, OsInputClearButton } from '@nimkit-overseas/chat_core_os'
import { AccountAuth } from '../auth/AccountAuth'
import { SessionState } from '../auth/SessionState'
import { isAccountValid, isPasswordValid } from '../auth/AuthValidation'

/** 欢迎和登录页共用纯品牌视图；不持有鉴权状态。 */
@ComponentV2
struct LoginBrand {
  @Param welcome: boolean = false
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Column({ space: 24 }) {
      Image($r('app.media.os_brand_logo')).width(96).height(96).objectFit(ImageFit.Contain).draggable(false)
      Text(this.welcome ? $r('app.string.os_welcome') : $r('app.string.os_app_name'))
        .fontSize(28).fontWeight(FontWeight.Medium).fontColor($r('app.color.os_text_primary')).textAlign(TextAlign.Center)
      Text($r('app.string.os_welcome_subtitle')).fontSize(14).lineHeight(22)
        .fontColor($r('app.color.os_text_secondary')).textAlign(TextAlign.Center)
    }.direction(this.ui.direction).width('100%').padding({ left: 24, right: 24 })
  }
}

@ComponentV2
export struct WelcomePage {
  @Event onStart: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Column({ space: 24 }) {
      Column() { LoginBrand({ welcome: true }) }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      Button($r('app.string.os_get_started')).width('100%').height(48).borderRadius(24)
        .fontSize(16).fontColor($r('app.color.os_on_control')).backgroundColor($r('app.color.os_link'))
        .onClick(() => this.onStart())
    }.width('100%').height('100%').padding({ left: 20, right: 20, bottom: 32 })
      .direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
  }
}

@ComponentV2
export struct AccountLoginPage {
  @Local account: string = ''
  @Local password: string = ''
  @Local submitting: boolean = false
  @Local ui: OsUiState = OsUiState.shared
  private alive: boolean = true
  private pageGeneration: number = 0

  aboutToAppear(): void {
    this.alive = true
    this.pageGeneration++
  }

  aboutToDisappear(): void {
    this.alive = false
    this.pageGeneration++
  }

  private toast(message: Resource): void { promptAction.showToast({ message: message }) }

  private async login(): Promise<void> {
    if (this.submitting) { return }
    if (!isAccountValid(this.account)) { this.toast($r('app.string.os_account_invalid')); return }
    if (!isPasswordValid(this.password)) { this.toast($r('app.string.os_password_invalid')); return }
    const generation = this.pageGeneration
    this.submitting = true
    try {
      const credential = await AccountAuth.credential(this.account, this.password)
      if (!this.alive || generation !== this.pageGeneration) { return }
      await SessionState.shared.login(getContext(this) as common.Context, credential)
    } catch (error) {
      if (this.alive && generation === this.pageGeneration) { this.toast($r('app.string.os_login_failed')) }
    } finally {
      this.submitting = false
    }
  }

  @Builder private accountField() {
    Column({ space: 8 }) {
      Text($r('app.string.os_account')).fontSize(12).fontColor($r('app.color.os_text_secondary')).width('100%').textAlign(TextAlign.Start)
      Row({ space: 4 }) {
        TextInput({ text: this.account, placeholder: $r('app.string.os_account') })
          .type(InputType.Normal).maxLength(64).fontSize(14).height(48).padding({ left: 16, right: 4 }).layoutWeight(1)
          .fontColor($r('app.color.os_text_primary')).placeholderColor($r('app.color.os_text_tertiary'))
          .backgroundColor(Color.Transparent)
          .onChange((value: string) => { this.account = value })
        OsInputClearButton({ active: this.account.length > 0, onClear: () => { this.account = '' } })
          .margin({ end: LengthMetrics.vp(8) })
      }.width('100%').height(48).backgroundColor($r('app.color.os_surface')).borderRadius(24)
        .direction(this.ui.direction)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder private passwordField() {
    Column({ space: 8 }) {
      Text($r('app.string.os_password')).fontSize(12).fontColor($r('app.color.os_text_secondary')).width('100%').textAlign(TextAlign.Start)
      Row({ space: 4 }) {
        TextInput({ text: this.password, placeholder: $r('app.string.os_password') })
          .type(InputType.Password).maxLength(64).fontSize(14).height(48).padding({ left: 16, right: 4 }).layoutWeight(1)
          .fontColor($r('app.color.os_text_primary')).placeholderColor($r('app.color.os_text_tertiary'))
          .backgroundColor(Color.Transparent)
          .enterKeyType(EnterKeyType.Done).onChange((value: string) => { this.password = value })
          .onSubmit(() => { this.login() })
        OsInputClearButton({ active: this.password.length > 0, onClear: () => { this.password = '' } })
          .margin({ end: LengthMetrics.vp(8) })
      }.width('100%').height(48).backgroundColor($r('app.color.os_surface')).borderRadius(24)
        .direction(this.ui.direction)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Scroll() {
        Column({ space: 24 }) {
          LoginBrand()
          this.accountField()
          this.passwordField()
          Button() {
            Row({ space: 8 }) {
              if (this.submitting) { LoadingProgress().width(20).height(20).color($r('app.color.os_on_control')) }
              Text($r('app.string.os_login')).fontSize(16).fontColor($r('app.color.os_on_control'))
            }.justifyContent(FlexAlign.Center)
          }.height(48).width('100%').borderRadius(24).backgroundColor($r('app.color.os_link'))
            .enabled(!this.submitting).onClick(() => { this.login() })
        }.width('100%').padding({ left: 20, right: 20, top: 32, bottom: 24 })
      }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
    }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
  }
}
