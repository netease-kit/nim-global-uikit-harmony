export interface MessagePushJumpData { sessionType: string; sessionId: string }
export interface MessagePushPayload {
  harmonyField: { payload: { notification: { category: string; clickAction: { actionType: number; data: MessagePushJumpData } } }; pushOptions: { testMessage: boolean } }
  harmonyPushType: number
}
export function buildMessagePushPayload(group: boolean, senderId: string, targetId: string): MessagePushPayload {
  return { harmonyField: { payload: { notification: { category: 'IM', clickAction: {
    actionType: 0, data: { sessionType: group ? 'team' : 'p2p', sessionId: group ? targetId : senderId }
  } } }, pushOptions: { testMessage: false } }, harmonyPushType: 0 }
}
