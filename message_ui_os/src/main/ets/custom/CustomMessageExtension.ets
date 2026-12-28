import { V2NIMMessage } from '@nimsdk/base'

/** 客户只扩展自己的custom raw，内置101/102的协议与展示仍由UIKit负责。 */
export interface CustomMessageFormat {
  /** 发送前格式化；返回SDK messageCreator可接收的raw附件字符串。 */
  formatSend(input: string): string
  /** 接收时解析成客户自有内容，原生SDK消息仍作为输入。 */
  parseReceived(message: V2NIMMessage): string | undefined
  /** 文本兜底摘要；富UI由客户自己提供Builder，不要求UIKit实现其业务。 */
  summary(message: V2NIMMessage): string
}
export class CustomMessageExtension {
  static formatter?: CustomMessageFormat
  /** 客户通过 wrapBuilder 包装原生 @Builder；仅非内置 custom 消息使用。 */
  static contentBuilder?: WrappedBuilder<[V2NIMMessage, string]>
}
