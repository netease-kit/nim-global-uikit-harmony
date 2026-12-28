import { OsIcon, OsGlassButton, OsUiState } from '@nimkit-overseas/chat_core_os'

/** 共享资源定位入口，只有既有定位与关闭两个动作。 */
@ComponentV2
export struct LocateMessageSheet {
  @Event onLocate: () => void = () => {}
  @Event onClose: () => void = () => {}
  @Local ui: OsUiState = OsUiState.shared
  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row() {}.width('100%').height('100%').backgroundColor($r('app.color.os_shadow')).onClick(() => this.onClose())
      Column({ space: 14 }) {
        Blank().width(32).height(4).borderRadius(2).backgroundColor($r('app.color.os_border'))
        Row({ space: 10 }) {
          Stack() { OsIcon({ source: $r('app.media.os_chat'), iconSize: 24, tint: $r('app.color.os_link') }) }
            .width(48).height(48).borderRadius(18).backgroundColor($r('app.color.os_surface'))
          Text($r('app.string.os_msg_locate')).fontSize(16).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.os_text_primary')).layoutWeight(1).maxLines(2)
          OsGlassButton({ source: $r('app.media.os_close'), label: $r('app.string.os_cancel'), buttonSize: 36,
            iconSize: 18, onPress: () => this.onClose() })
        }.direction(this.ui.direction).width('100%')
        Button($r('app.string.os_msg_locate')).width('100%').height(44).borderRadius(24).fontSize(14)
          .fontColor($r('app.color.os_on_bubble_outgoing')).backgroundColor($r('app.color.os_bubble_outgoing')).onClick(() => this.onLocate())
        Button($r('app.string.os_cancel')).width('100%').height(40).borderRadius(22).fontSize(14)
          .fontColor($r('app.color.os_text_secondary')).backgroundColor($r('app.color.os_surface')).onClick(() => this.onClose())
      }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 18 })
        .backgroundColor($r('app.color.os_glass_background')).backgroundBlurStyle(BlurStyle.Thin)
        .borderRadius({ topLeft: 28, topRight: 28 })
    }.width('100%').height('100%').direction(this.ui.direction)
  }
}
