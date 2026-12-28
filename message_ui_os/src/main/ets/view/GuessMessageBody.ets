export function guessLabel(value: number): Resource {
  return value === 2 ? $r('app.string.os_guess_scissors') : value === 3 ?
    $r('app.string.os_guess_paper') : $r('app.string.os_guess_rock')
}

/** Android原素材88px/xhdpi，等效44vp；SDK消息本身保持不变。 */
@ComponentV2
export struct GuessMessageBody {
  @Param @Require value: number
  build() {
    Image(this.value === 2 ? $r('app.media.os_guess_scissors') : this.value === 3 ?
      $r('app.media.os_guess_paper') : $r('app.media.os_guess_rock'))
      .width(44).height(44).objectFit(ImageFit.Contain).draggable(false).accessibilityText(guessLabel(this.value))
  }
}
