const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file = path.join(__dirname, '../src/main/ets/state/MessagePins.ets')
function emitter() {
  const handlers = new Map()
  return { on(name, fn) { if (!handlers.has(name)) handlers.set(name, new Set()); handlers.get(name).add(fn) },
    off(name, fn) { handlers.get(name)?.delete(fn) }, emit(name, ...values) { [...(handlers.get(name) || [])].forEach(fn => fn(...values)) },
    count(name) { return handlers.get(name)?.size || 0 } }
}
function deferred() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b }); return { promise, resolve, reject } }
const tick = () => new Promise(resolve => setImmediate(resolve))
function setup() {
  let account = 'me'
  const calls = []
  const sdk = { loginService: Object.assign(emitter(), { getLoginUser: () => account }),
    teamService: Object.assign(emitter(), { getTeamMemberListByIds: async () => [] }),
    conversationIdUtil: { parseConversationTargetId: id => id.split(':')[1],
      parseConversationType: id => id.startsWith('super:') ? 3 : id.startsWith('team:') ? 2 : 1 },
    messageService: Object.assign(emitter(), { getPinnedMessageList: async () => [], getMessageListByRefers: async () => [],
      pinMessage: async item => calls.push(['pin', item]), unpinMessage: async item => calls.push(['unpin', item]) }),
    userService: Object.assign(emitter(), { getUserList: async ids => ids.map(accountId => ({ accountId, name: accountId + ' name' })) }),
    friendService: Object.assign(emitter(), { getFriendByIds: async () => [] }) }
  const native = { V2NIMMessagePinState: { V2NIM_MESSAGE_PIN_STATE_NOT_PINNED: 0 },
    V2NIMTeamType: { V2NIM_TEAM_TYPE_NORMAL: 1, V2NIM_TEAM_TYPE_SUPER: 2 },
    V2NIMConversationType: { V2NIM_CONVERSATION_TYPE_SUPER_TEAM: 3 },
    V2NIMErrorCode: { V2NIM_ERROR_CODE_PIN_ALREADY_EXIST: 107322, V2NIM_ERROR_CODE_PIN_NOT_EXIST: 107320 },
    V2NIMLoginStatus: { V2NIM_LOGIN_STATUS_LOGOUT: 0, V2NIM_LOGIN_STATUS_LOGINED: 1 } }
  class MessageModel { constructor(message) { this.message = message; this.recalled = false } }
  const core = { ChatCore: { sdk }, osDisplayName: (id, user, friend, member, self) => (self ? '' : friend?.alias) || user?.name || id }
  const context = { exports: {}, require: name => name === '@nimsdk/base' ? native : name.includes('chat_core_os') ? core : { MessageModel },
    ObservedV2: item => item, Trace: () => {}, Set, Map }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { target: 9, module: 1, experimentalDecorators: true }
  }).outputText, context)
  const pins = new context.exports.MessagePins()
  const session = { conversationId: 'p2p:peer', blocked: false, isGroup: false, find: () => undefined }
  const model = new MessageModel({ messageClientId: 'm', conversationId: session.conversationId,
    sendingState: 1, messageType: 0, messageStatus: {}, senderId: 'peer', text: 'native text', createTime: 10 })
  return { pins, sdk, calls, session, model, setAccount: value => { account = value } }
}
function pin(model, operator = 'peer', time = 1) {
  return { messageRefer: model.message, operatorId: operator, createTime: time, updateTime: time }
}
function notify(x, item, pinState = 1) { x.sdk.messageService.emit('onMessagePinNotification', { pin: item, pinState }) }

test('show loads native pins and messages; list orders the latest pinned message first by pin createTime', async () => {
  const x = setup(), first = pin(x.model, 'peer', 20), latestMessage = { ...x.model.message, messageClientId: 'latest', createTime: 30 }
  const latest = { ...first, messageRefer: latestMessage, createTime: 5 }
  x.sdk.messageService.getPinnedMessageList = async () => [first, latest]
  x.sdk.messageService.getMessageListByRefers = async refs => refs.map(ref => ref.messageClientId === 'latest' ? latestMessage : x.model.message)
  await x.pins.show(x.session)
  assert.equal(x.pins.items[0], first)
  assert.equal(x.pins.items[1], latest)
  assert.equal(x.pins.modelFor(latest).message, latestMessage)
  assert.equal(x.pins.isPinned(x.model), true)
  assert.equal(x.pins.operatorName(x.model), 'peer name')
})

test('marked-by operator name prefers remark, then group nickname, then personal nickname', async () => {
  const x = setup(); await x.pins.show(x.session)
  const item = pin(x.model)
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  await x.pins.show(x.session)
  x.pins.users = [{ accountId: 'peer', name: 'Personal' }]
  x.pins.friends = [{ accountId: 'peer', alias: 'Remark', userProfile: { name: 'Profile' } }]
  x.pins.members = [{ accountId: 'peer', teamId: 'team', teamNick: 'Group Nick' }]
  assert.equal(x.pins.operatorName(x.model), 'Remark')
  x.pins.friends = [{ accountId: 'peer', alias: '', userProfile: { name: 'Profile' } }]
  assert.equal(x.pins.operatorName(x.model), 'Group Nick')
  x.pins.members = []
  assert.equal(x.pins.operatorName(x.model), 'Personal')
})

test('notifications update only the active conversation, retain native objects, and update operator names', async () => {
  const x = setup(); await x.pins.show(x.session)
  const item = pin(x.model)
  notify(x, item); await tick()
  assert.equal(x.pins.items[0], item)
  x.sdk.friendService.emit('onFriendInfoChanged', { accountId: 'peer', alias: 'Alias' })
  assert.equal(x.pins.operatorName(x.model), 'Alias')
  notify(x, { ...item, messageRefer: { ...item.messageRefer, conversationId: 'other' } }, 0)
  assert.equal(x.pins.isPinned(x.model), true)
  notify(x, item, 0)
  assert.equal(x.pins.isPinned(x.model), false)
})

test('an in-flight list query replays add/remove notifications instead of resurrecting stale pins', async () => {
  const x = setup(), pending = deferred(), stale = pin(x.model)
  x.sdk.messageService.getPinnedMessageList = () => pending.promise
  const loading = x.pins.show(x.session)
  notify(x, stale, 0)
  const added = { ...stale, messageRefer: { ...stale.messageRefer, messageClientId: 'new' }, createTime: 5 }
  notify(x, added)
  pending.resolve([stale]); await loading
  assert.equal(x.pins.items.length, 1)
  assert.equal(x.pins.items[0], added)
})

test('toggle passes native SDK message/refer and trusts real notifications before showing success', async () => {
  const x = setup(); await x.pins.show(x.session)
  assert.equal(await x.pins.toggle(x.model), true)
  assert.equal(x.calls[0][1], x.model.message)
  assert.equal(x.pins.isPinned(x.model), false)
  const item = pin(x.model); notify(x, item)
  assert.equal(await x.pins.toggle(x.model), true)
  assert.equal(x.calls[1][1], item.messageRefer)
  assert.equal(x.pins.isPinned(x.model), true)
  notify(x, item, 0); assert.equal(x.pins.isPinned(x.model), false)
})

test('failed mutations preserve current pins, reject duplicates and do not invent group admin permission', async () => {
  const x = setup(); await x.pins.show(x.session)
  const item = pin(x.model); notify(x, item)
  x.sdk.messageService.unpinMessage = async () => { throw Error('denied') }
  assert.equal(await x.pins.toggle(x.model), false)
  assert.equal(x.pins.items[0], item)
  const pending = deferred(); x.sdk.messageService.unpinMessage = () => pending.promise
  const request = x.pins.toggle(x.model)
  assert.equal(await x.pins.toggle(x.model), false)
  pending.resolve(); await request
  x.session.isGroup = true; x.session.mineMember = { memberRole: 0, inTeam: true }; x.session.team = { isValidTeam: true }
  assert.equal(x.pins.canToggle(x.model), true)
})

test('unsupported, failed, recalled, antispam and wrong-conversation messages cannot be pinned', async () => {
  const x = setup(); await x.pins.show(x.session)
  for (const change of [{ messageType: 12 }, { messageType: 5 }, { sendingState: 2 },
    { messageStatus: { errorCode: 403 } }, { localExtension: '{"isServerAntispam":true}' },
    { conversationId: 'other' }, { messageType: 100 }]) {
    const candidate = { ...x.model, message: { ...x.model.message, ...change } }
    assert.equal(x.pins.canToggle(candidate), false)
  }
  x.model.recalled = true; assert.equal(x.pins.canToggle(x.model), false)
  assert.equal(x.calls.length, 0)
})

test('live identity changes win over a pending profile query and friend aliases survive profile failures', async () => {
  const x = setup(), item = pin(x.model), pending = deferred()
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  x.sdk.friendService.getFriendByIds = () => pending.promise
  const loading = x.pins.show(x.session); await tick()
  x.sdk.friendService.emit('onFriendInfoChanged', { accountId: 'peer', alias: 'New alias' })
  pending.resolve([{ accountId: 'peer', alias: 'Stale alias' }]); await loading
  assert.equal(x.pins.operatorName(x.model), 'New alias')
  x.sdk.userService.getUserList = async () => { throw Error('profile unavailable') }
  x.sdk.friendService.getFriendByIds = async () => [{ accountId: 'peer', alias: 'Available alias' }]
  await x.pins.refresh()
  assert.equal(x.pins.operatorName(x.model), 'Available alias')
})

test('already-pinned and missing-pin SDK errors converge from a readback without fabricating metadata', async () => {
  const x = setup(), item = pin(x.model)
  await x.pins.show(x.session)
  x.sdk.messageService.pinMessage = async () => { throw { code: 107322 } }
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  assert.equal(await x.pins.toggle(x.model), true)
  assert.equal(x.pins.items[0], item)
  x.sdk.messageService.unpinMessage = async () => { throw { code: 107320 } }
  x.sdk.messageService.getPinnedMessageList = async () => []
  assert.equal(await x.pins.toggle(x.model), true)
  assert.equal(x.pins.items.length, 0)
})

test('hide detaches every listener and late results cannot update a later page or account', async () => {
  const x = setup(), pending = deferred()
  x.sdk.messageService.getPinnedMessageList = () => pending.promise
  const loading = x.pins.show(x.session)
  assert.equal(x.sdk.messageService.count('onMessagePinNotification'), 1)
  x.pins.hide()
  assert.equal(x.sdk.messageService.count('onMessagePinNotification'), 0)
  assert.equal(x.sdk.loginService.count('onLoginStatus'), 0)
  assert.equal(x.sdk.userService.count('onUserProfileChanged'), 0)
  assert.equal(x.sdk.friendService.count('onFriendInfoChanged'), 0)
  pending.resolve([pin(x.model)]); await loading
  assert.equal(x.pins.items.length, 0)
  x.sdk.messageService.getPinnedMessageList = async () => [pin(x.model)]
  await x.pins.show(x.session)
  x.setAccount('other'); assert.equal(x.pins.canToggle(x.model), false)
  x.sdk.loginService.emit('onLoginStatus', 0)
  assert.equal(x.pins.items.length, 0)
})

test('delete and revoke notifications remove markers and list entries even while list loading', async () => {
  const x = setup(), item = pin(x.model)
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  await x.pins.show(x.session)
  x.sdk.messageService.emit('onMessageDeletedNotifications', [{ messageRefer: x.model.message }])
  assert.equal(x.pins.items.length, 0)
  await x.pins.refresh()
  assert.equal(x.pins.items.length, 0)
})

test('pin list resolves native models by message reference without duplicating a loaded chat model', async () => {
  const x = setup(), item = pin(x.model)
  x.session.find = id => id === 'm' ? x.model : undefined
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  await x.pins.show(x.session)
  assert.equal(x.pins.modelFor(item), x.model)
  assert.equal(x.pins.modelFor({ ...item, messageRefer: { ...item.messageRefer, conversationId: 'other' } }), undefined)
})

test('an unavailable pinned message can still be unpinned using its native SDK reference', async () => {
  const x = setup(), item = pin(x.model)
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  await x.pins.show(x.session)
  assert.equal(x.pins.modelFor(item), undefined)
  assert.equal(x.pins.canUnpin(item), true)
  assert.equal(await x.pins.unpin(item), true)
  assert.equal(x.calls[0][0], 'unpin'); assert.equal(x.calls[0][1], item.messageRefer)
  x.pins.hide(); assert.equal(x.pins.canUnpin(item), false)
  assert.equal(await x.pins.unpin(item), false)
})

test('pin-list unpin ignores duplicate taps, stale accounts and pins from another conversation', async () => {
  const x = setup(), item = pin(x.model), pending = deferred()
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  await x.pins.show(x.session)
  x.sdk.messageService.unpinMessage = () => pending.promise
  const request = x.pins.unpin(item)
  assert.equal(x.pins.canUnpin(item), false)
  assert.equal(await x.pins.unpin(item), false)
  assert.equal(await x.pins.unpin({ ...item, messageRefer: { ...item.messageRefer, conversationId: 'other' } }), false)
  x.setAccount('other'); pending.resolve(); assert.equal(await request, false)
})

test('returning to Mark revalidates hydrated bodies removed while the list was hidden', async () => {
  const x = setup(), item = pin(x.model)
  let bodyReads = 0
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  x.sdk.messageService.getMessageListByRefers = async () => { bodyReads++; return [x.model.message] }
  await x.pins.show(x.session); assert.ok(x.pins.modelFor(item))
  x.pins.hide()
  x.sdk.messageService.getMessageListByRefers = async () => { bodyReads++; return [] }
  await x.pins.show(x.session)
  assert.equal(bodyReads, 2)
  assert.equal(x.pins.modelFor(item), undefined)
  assert.equal(x.pins.canUnpin(item), true)
})

test('hydrated recalled or antispam bodies never expose old original content in Mark', async () => {
  for (const localExtension of ['{"revoke_message_local":true}', '{"isServerAntispam":true}']) {
    const x = setup(), item = pin(x.model)
    x.sdk.messageService.getPinnedMessageList = async () => [item]
    x.sdk.messageService.getMessageListByRefers = async () => [{ ...x.model.message, localExtension }]
    await x.pins.show(x.session)
    assert.equal(x.pins.modelFor(item), undefined)
    assert.equal(x.pins.canUnpin(item), true)
  }
})

test('Pin hydration resolves the original sender as well as the operator without copying SDK profiles', async () => {
  const x = setup(), item = pin(x.model, 'operator'), user = { accountId: 'peer', name: 'Sender' }
  const friend = { accountId: 'peer', alias: 'Sender alias', userProfile: user }
  const requested = []
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  x.sdk.messageService.getMessageListByRefers = async () => [x.model.message]
  x.sdk.userService.getUserList = async ids => { requested.push(Array.from(ids)); return [user] }
  x.sdk.friendService.getFriendByIds = async ids => { requested.push(Array.from(ids)); return [friend] }
  await x.pins.show(x.session)
  assert.ok(requested.every(ids => ids.includes('peer') && ids.includes('operator')))
  assert.equal(x.pins.users.find(value => value.accountId === 'peer'), user)
  assert.equal(x.pins.friends.find(value => value.accountId === 'peer'), friend)
  assert.equal(x.pins.modelFor(item).message, x.model.message)
})

test('Pin hydration reuses complete sender profiles already loaded by the chat', async () => {
  const x = setup(), item = pin(x.model, 'operator'), requested = []
  x.model.sender = { accountId: 'peer', name: 'Sender' }
  x.model.senderFriend = { accountId: 'peer', alias: 'Alias' }
  x.session.find = () => x.model
  x.sdk.messageService.getPinnedMessageList = async () => [item]
  x.sdk.userService.getUserList = async ids => { requested.push(Array.from(ids)); return [] }
  x.sdk.friendService.getFriendByIds = async ids => { requested.push(Array.from(ids)); return [] }
  await x.pins.show(x.session)
  assert.deepEqual(requested, [['operator'], ['operator']])
  assert.equal(x.pins.modelFor(item), x.model)
})

function groupSetup(type = 'team') {
  const x = setup()
  x.session.conversationId = `${type}:group`
  x.session.isGroup = true
  x.model.message.conversationId = x.session.conversationId
  x.sdk.messageService.getPinnedMessageList = async () => [pin(x.model)]
  x.sdk.messageService.getMessageListByRefers = async () => [x.model.message]
  return x
}

test('historical group Pins hydrate native members with real conversation target and NORMAL/SUPER type', async () => {
  for (const type of ['team', 'super']) {
    const x = groupSetup(type), member = { accountId: 'peer', teamId: 'group', teamNick: 'Group Nick' }, requests = []
    x.sdk.teamService.getTeamMemberListByIds = async (target, teamType, ids) => {
      requests.push([target, teamType, Array.from(ids)]); return [member]
    }
    await x.pins.show(x.session)
    assert.deepEqual(requests, [['group', type === 'super' ? 2 : 1, ['peer']]])
    assert.equal(x.pins.members[0], member)
    assert.equal(x.pins.modelFor(pin(x.model)).message, x.model.message)
  }
})

test('Pin member hydration reuses chat membership and gracefully accepts departed senders', async () => {
  const x = groupSetup(), member = { accountId: 'peer', teamId: 'group', teamNick: 'Already Loaded' }
  let requests = 0
  x.model.senderMember = member
  x.session.find = () => x.model
  x.sdk.teamService.getTeamMemberListByIds = async () => { requests++; return [] }
  await x.pins.show(x.session)
  assert.equal(requests, 0); assert.equal(x.pins.modelFor(pin(x.model)).senderMember, member)
  x.session.find = () => undefined
  await x.pins.show(x.session)
  assert.equal(requests, 1); assert.equal(x.pins.members.length, 0)
})

test('Pin member queries cannot overwrite newer nickname or removal events and detach while hidden', async () => {
  const x = groupSetup(), pending = deferred(), fresh = { accountId: 'peer', teamId: 'group', teamNick: 'Newest' }
  x.sdk.teamService.getTeamMemberListByIds = () => pending.promise
  const showing = x.pins.show(x.session); await tick()
  x.sdk.teamService.emit('onTeamMemberInfoUpdated', [fresh])
  pending.resolve([{ accountId: 'peer', teamId: 'group', teamNick: 'Stale' }]); await showing
  assert.equal(x.pins.members[0], fresh)
  x.sdk.teamService.emit('onTeamMemberLeft', [fresh])
  assert.equal(x.pins.members.length, 0)
  const removed = deferred()
  x.sdk.teamService.getTeamMemberListByIds = () => removed.promise
  const removing = x.pins.refresh(); await tick()
  x.sdk.teamService.emit('onTeamMemberLeft', [fresh])
  removed.resolve([fresh]); await removing
  assert.equal(x.pins.members.length, 0)
  x.sdk.teamService.emit('onTeamMemberJoined', [fresh])
  assert.equal(x.pins.members[0], fresh)
  x.sdk.teamService.emit('onTeamMemberKicked', 'owner', [fresh])
  assert.equal(x.pins.members.length, 0)
  const late = deferred()
  x.sdk.teamService.getTeamMemberListByIds = () => late.promise
  const refreshing = x.pins.refresh(); await tick()
  x.pins.hide()
  for (const event of ['onTeamMemberInfoUpdated', 'onTeamMemberJoined', 'onTeamMemberLeft', 'onTeamMemberKicked']) {
    assert.equal(x.sdk.teamService.count(event), 0)
  }
  late.resolve([fresh]); await refreshing
  assert.equal(x.pins.members.length, 0)
})
