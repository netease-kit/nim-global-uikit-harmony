import { V2NIMConversation, V2NIMLocalConversation } from '@nimsdk/base'

/** 原生SDK实体直接持有；仅增加必要的列表UI状态。 */
@ObservedV2
export class ConversationModel {
  @Trace conversation: V2NIMConversation | V2NIMLocalConversation
  @Trace selected: boolean = false
  constructor(conversation: V2NIMConversation | V2NIMLocalConversation) {
    this.conversation = conversation
  }
}
