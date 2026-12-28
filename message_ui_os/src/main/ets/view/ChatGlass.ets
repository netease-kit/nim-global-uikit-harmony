import { OsEdgeGlass } from '@nimkit-overseas/chat_core_os'

/** 聊天与主列表共用相同材质，保留原组件入口。 */
@ComponentV2
export struct ChatGlass {
  @Param bottom: boolean = false
  build() {
    OsEdgeGlass({ bottom: this.bottom })
  }
}
