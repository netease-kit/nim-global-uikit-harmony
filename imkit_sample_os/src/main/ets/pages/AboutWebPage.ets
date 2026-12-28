import { webview } from '@kit.ArkWeb'
import { OsDestinationHeader, OsUiState } from '@nimkit-overseas/chat_core_os'

const ABOUT_URL = 'https://commsease.com/'

@ComponentV2
export struct AboutWebPage {
  @Local pathStack: NavPathStack = new NavPathStack()
  @Local ui: OsUiState = OsUiState.shared
  @Local isLoading: boolean = true
  private webController: webview.WebviewController = new webview.WebviewController()

  build() {
    NavDestination() {
      Column() {
        OsDestinationHeader({ title: $r('app.string.os_about'), onBack: () => this.pathStack.pop() })
        Stack() {
          Web({ src: ABOUT_URL, controller: this.webController })
            .onAppear(() => { webview.WebviewController.prepareForPageLoad(ABOUT_URL, true, 2) })
            .onRefreshAccessedHistory(() => { this.isLoading = false })
            .onPageEnd(() => { this.isLoading = false })
          if (this.isLoading) {
            LoadingProgress().width(48).height(48).color($r('app.color.os_text_tertiary'))
          }
        }.width('100%').layoutWeight(1)
      }.width('100%').height('100%').direction(this.ui.direction).backgroundColor($r('app.color.os_background'))
    }.hideTitleBar(true).backgroundColor($r('app.color.os_background'))
      .onReady((context: NavDestinationContext) => { this.pathStack = context.pathStack })
  }
}

@Builder
export function AboutWebBuilder() { AboutWebPage() }
