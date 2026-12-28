const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const enums = {
  V2NIMTeamMemberRole: { V2NIM_TEAM_MEMBER_ROLE_NORMAL: 0, V2NIM_TEAM_MEMBER_ROLE_OWNER: 1, V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2 },
  V2NIMTeamInviteMode: { V2NIM_TEAM_INVITE_MODE_ALL: 1, V2NIM_TEAM_INVITE_MODE_MANAGER: 0 },
  V2NIMTeamUpdateInfoMode: { V2NIM_TEAM_UPDATE_INFO_MODE_ALL: 1, V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER: 0 },
  V2NIMTeamUpdateExtensionMode: { V2NIM_TEAM_UPDATE_EXTENSION_MODE_MANAGER: 0 },
  V2NIMTeamAgreeMode: { V2NIM_TEAM_AGREE_MODE_NO_AUTH: 1 },
  V2NIMFriendAddMode: { V2NIM_FRIEND_MODE_TYPE_APPLY: 2 },
  V2NIMFriendAddApplicationStatus: { V2NIM_FRIEND_ADD_APPLICATION_STATUS_INIT: 0 },
  V2NIMTeamJoinActionType: { V2NIM_TEAM_JOIN_ACTION_TYPE_APPLICATION: 0, V2NIM_TEAM_JOIN_ACTION_TYPE_INVITATION: 2 },
  V2NIMTeamJoinActionStatus: { V2NIM_TEAM_JOIN_ACTION_STATUS_INIT: 0 },
  V2NIMTeamType: { V2NIM_TEAM_TYPE_NORMAL: 1 },
  V2NIMTeamJoinMode: { V2NIM_TEAM_JOIN_MODE_INVITE: 2, V2NIM_TEAM_JOIN_MODE_FREE: 0 },
  V2NIMTeamChatBannedMode: { V2NIM_TEAM_CHAT_BANNED_MODE_UNBAN: 0, V2NIM_TEAM_CHAT_BANNED_MODE_BANNED_NORMAL: 1 },
  V2NIMLoginStatus: { V2NIM_LOGIN_STATUS_LOGOUT: 0, V2NIM_LOGIN_STATUS_LOGINED: 1 },
  V2NIMDataSyncState: { V2NIM_DATA_SYNC_STATE_COMPLETED: 3 },
  V2NIMMessageType: { V2NIM_MESSAGE_TYPE_IMAGE: 1, V2NIM_MESSAGE_TYPE_VIDEO: 3, V2NIM_MESSAGE_TYPE_FILE: 6 }
}
function emitter() {
  const listeners = new Map()
  return {
    listeners,
    on(name, callback) { if (!listeners.has(name)) listeners.set(name, new Set()); listeners.get(name).add(callback) },
    off(name, callback) { listeners.get(name)?.delete(callback) },
    emit(name, ...args) { for (const callback of [...(listeners.get(name) || [])]) callback(...args) },
    listenerCount() { return [...listeners.values()].reduce((total, callbacks) => total + callbacks.size, 0) }
  }
}
function harness() {
  let account = 'self'
  const toasts = []
  const sdk = {
    friendService: Object.assign(emitter(), {
      getAddApplicationUnreadCount: async () => 0, getFriendList: async () => [], getFriendByIds: async () => [], getAddApplicationList: async () => ({ infos: [], finished: true, offset: 0 }), setAddApplicationRead: async () => {}
    }),
    userService: Object.assign(emitter(), { getUserList: async () => [], getUserListFromCloud: async () => [], getBlockList: async () => [], removeUserFromBlockList: async () => {} }),
    teamService: Object.assign(emitter(), { getTeamJoinActionInfoUnreadCount: async () => 0, getJoinedTeamList: async () => [], getTeamJoinActionInfoList: async () => ({ infos: [], finished: true, offset: 0 }), setTeamJoinActionInfoRead: async () => {} }),
    subscriptionService: Object.assign(emitter(), { subscribeUserStatus: async () => [], unsubscribeUserStatus: async () => [] }),
    loginService: Object.assign(emitter(), { getLoginUser: () => account }),
    messageService: { searchLocalMessages: async () => ({ items: [], hasMore: false }) },
    conversationIdUtil: { p2pConversationId: id => `p2p:${id}`, teamConversationId: id => `team:${id}` },
    storageService: {}
  }
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/state/ContactState.ets'), 'utf8')
    .replace(/@ObservedV2\s*/g, '').replace(/@Trace\s*/g, '').replace(/@Computed\s*/g, '')
  const module = { exports: {} }
  const picker = { uris: [], async select() { return { photoUris: this.uris } } }
  const fileIo = { OpenMode: { READ_ONLY: 0 }, open: async () => ({ fd: 1 }), copyFile: async () => {}, close: async () => {}, unlink: async () => {} }
  const identity = { exports: {} }
  const identitySource = fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/ets/utils/OsIdentity.ets'), 'utf8')
  vm.runInNewContext(ts.transpileModule(identitySource, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText, identity)
  const search = { exports: {}, require: () => identity.exports }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/ets/utils/OsPersonSearch.ets'), 'utf8'), { compilerOptions: { module: 1, target: 9 } }).outputText, search)
  const kind = { exports: {}, require: () => enums }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/ets/config/OsTeamKind.ets'), 'utf8'), { compilerOptions: { module: 1, target: 9 } }).outputText, kind)
  const nativeModules = {
    '@nimsdk/base': enums,
    '@nimkit-overseas/chat_core_os': { ...identity.exports, ...search.exports, ...kind.exports, ChatCore: { sdk } },
    '@kit.ArkUI': { promptAction: { showToast: options => toasts.push(options.message) } },
    '@kit.MediaLibraryKit': { photoAccessHelper: { PhotoSelectOptions: class {}, PhotoViewMIMETypes: { IMAGE_TYPE: 'image/*' }, PhotoViewPicker: class { select() { return picker.select() } } } },
    '@kit.CoreFileKit': { fileIo }
  }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText,
    { exports: module.exports, require: name => { if (!(name in nativeModules)) throw Error(`Unexpected import ${name}`); return nativeModules[name] }, $r: (key, ...values) => ({ key, values }) })
  return { ContactState: module.exports.ContactState, sdk, toasts, picker, fileIo, setAccount(value) { account = value } }
}
function deferred() { let resolve, reject; const promise = new Promise((done, fail) => { resolve = done; reject = fail }); return { promise, resolve, reject } }
async function settle() { for (let pass = 0; pass < 15; pass++) await Promise.resolve() }
module.exports = { harness, deferred, settle }
