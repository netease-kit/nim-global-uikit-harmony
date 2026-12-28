const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function emitter() {
  const events = new Map()
  return { on(n, fn) { if (!events.has(n)) events.set(n, new Set()); events.get(n).add(fn) },
    off(n, fn) { events.get(n)?.delete(fn) }, emit(n, ...args) { [...(events.get(n) ?? [])].forEach(fn => fn(...args)) } }
}
function harness(options = {}) {
  const calls = []
  let blocked = [], friends = ['peer']
  const sdk = {
    loginService: Object.assign(emitter(), { getLoginUser: () => 'me' }),
    friendService: Object.assign(emitter(), { checkFriend: async ids => Object.fromEntries(ids.map(id => [id, friends.includes(id)])),
      getFriendByIds: async ids => ids.filter(id => friends.includes(id)).map(accountId => ({ accountId })), getFriendList: async () => friends.map(accountId => ({ accountId })) }),
    userService: Object.assign(emitter(), { getBlockList: async () => blocked, getUserList: async ids => ids.map(accountId => ({ accountId, name: accountId })) }),
    subscriptionService: Object.assign(emitter(), { subscribeUserStatus: async () => [], unsubscribeUserStatus: async () => [] }),
    notificationService: Object.assign(emitter(), { sendCustomNotification: async () => {} }),
    teamService: Object.assign(emitter(), {}),
    messageService: Object.assign(emitter(), { getMessageListEx: async () => ({ messages: [], hasMore: false }), getP2PMessageReceipt: async () => ({ conversationId: 'p2p:peer', timestamp: 0 }),
      getQuickCommentList: async () => ({}), sendP2PMessageReceipt: async () => {}, getMessageListByRefers: async () => [],
      sendMessage: async (message, conversationId) => { calls.push(['send', conversationId]); return { message: { ...message, conversationId, sendingState: 1 } } } }),
    localConversationService: { getConversation: async id => ({ conversationId: id, unreadCount: 3 }), getConversationReadTime: async () => { calls.push(['readTime']); return 100 },
      clearUnreadCountByIds: async () => { calls.push(['clearUnread']) }, markConversationRead: async () => { calls.push(['markRead']); return 200 }, createConversation: async id => { calls.push(['create', id]) } },
    conversationIdUtil: { parseConversationType: id => id.startsWith('team:') ? 2 : 1, parseConversationTargetId: id => id.split(':')[1], p2pConversationId: id => 'p2p:' + id },
    messageCreator: { createTextMessage: text => ({ messageClientId: 'sent', senderId: 'me', messageType: 0, text, createTime: 200, sendingState: 1, isSelf: true, messageStatus: {} }),
      createCustomMessage: (text, raw) => ({ messageClientId: 'custom', senderId: 'me', messageType: 100, text, attachment: { raw }, createTime: 200, sendingState: 1, isSelf: true, messageStatus: {} }),
      createForwardMessage: message => ({ ...message, messageClientId: 'forward' }) },
    storageUtil: { getVideoCoverUrl: async attachment => { calls.push(['cover', attachment.url]); return { url: attachment.url + '?cover' } } },
    storageService: {},
    messageConverter: { messageSerialization: JSON.stringify, messageDeserialization: JSON.parse }
  }
  const native = {
    V2NIMMessageAIStatus: { V2NIM_MESSAGE_AI_STATUS_RESPONSE: 2 },
    V2NIMMessageAIStreamStatus: { V2NIM_MESSAGE_AI_STREAM_STATUS_NONE: 0, V2NIM_MESSAGE_AI_STREAM_STATUS_PLACEHOLDER: 1, V2NIM_MESSAGE_AI_STREAM_STATUS_STREAMING: -1, V2NIM_MESSAGE_AI_STREAM_STATUS_STOPPED: 2, V2NIM_MESSAGE_AI_STREAM_STATUS_UPDATED: 3, V2NIM_MESSAGE_AI_STREAM_STATUS_GENERATED: 4, V2NIM_MESSAGE_AI_STREAM_STATUS_ABORTED: 5 },
    V2NIMMessageType: { V2NIM_MESSAGE_TYPE_TEXT: 0, V2NIM_MESSAGE_TYPE_IMAGE: 1, V2NIM_MESSAGE_TYPE_AUDIO: 2, V2NIM_MESSAGE_TYPE_VIDEO: 3, V2NIM_MESSAGE_TYPE_LOCATION: 4, V2NIM_MESSAGE_TYPE_FILE: 6, V2NIM_MESSAGE_TYPE_CALL: 12, V2NIM_MESSAGE_TYPE_CUSTOM: 100 },
    V2NIMMessageSearchType: { V2NIM_MESSAGE_SEARCH_TYPE_TEXT_RECOGNITION: 1 },
    V2NIMMessageSendingState: { V2NIM_MESSAGE_SENDING_STATE_SUCCEEDED: 1, V2NIM_MESSAGE_SENDING_STATE_FAILED: 2 },
    V2NIMConversationType: { V2NIM_CONVERSATION_TYPE_P2P: 1, V2NIM_CONVERSATION_TYPE_TEAM: 2, V2NIM_CONVERSATION_TYPE_SUPER_TEAM: 3 },
    V2NIMQueryDirection: { V2NIM_QUERY_DIRECTION_DESC: 0, V2NIM_QUERY_DIRECTION_ASC: 1 },
    V2NIMTeamType: { V2NIM_TEAM_TYPE_NORMAL: 1, V2NIM_TEAM_TYPE_SUPER: 2 }, V2NIMLoginStatus: { V2NIM_LOGIN_STATUS_LOGOUT: 0 },
    V2NIMFriendAddMode: { V2NIM_FRIEND_MODE_TYPE_APPLY: 2 }
  }
  const cache = new Map()
  function load(file) {
    file = path.resolve(file)
    if (cache.has(file)) return cache.get(file)
    let source = fs.readFileSync(file, 'utf8').replace(/@ObservedV2\s*/g, '').replace(/@Trace\s*/g, '').replace(/@Computed\s*/g, '')
    const module = { exports: {} }; cache.set(file, module.exports)
    const requireModule = name => {
      if (name === '@nimsdk/base') return native
      if (name.includes('chat_core_os')) return { ...load(path.join(__dirname, '../../chat_core_os/src/main/ets/utils/OsIdentity.ets')), ChatCore: { sdk, localConversation: true } }
      if (name === '@kit.ArkData') return { preferences: options.preferences ?? {} }
      if (name === '@ohos.file.fs' || name === '@ohos.file.hash') return { default: {} }
      if (name.startsWith('@')) return {}
      const base = path.resolve(path.dirname(file), name)
      return load(fs.existsSync(base + '.ets') ? base + '.ets' : base + '.ts')
    }
    vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText,
      { exports: module.exports, require: requireModule, console, setTimeout, clearTimeout, $r: key => ({ id: key }), Map, Set })
    return module.exports
  }
  const { MessageState } = load(path.join(__dirname, '../src/main/ets/state/MessageState.ets'))
  const { MessageModel } = load(path.join(__dirname, '../src/main/ets/model/MessageModel.ets'))
  const { CustomMessageExtension } = load(path.join(__dirname, '../src/main/ets/custom/CustomMessageExtension.ets'))
  const state = MessageState.shared; MessageState.detach(); MessageState.attach(options.context)
  return { state, sdk, calls, MessageModel, CustomMessageExtension, setBlocked(ids) { blocked = ids }, setFriends(ids) { friends = ids } }
}
function message(overrides = {}) { return { messageClientId: 'm', conversationId: 'p2p:peer', senderId: 'peer', messageType: 0, createTime: 150,
  sendingState: 1, isSelf: false, messageStatus: {}, text: 'hello', ...overrides } }
module.exports = { harness, message }
