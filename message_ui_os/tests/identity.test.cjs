const test = require('node:test')
const assert = require('node:assert/strict')
const { harness, message } = require('./state-harness.cjs')
test('历史消息名称优先备注，但头像占位名仍取资料名；备注回调同步到当前消息', async () => {
  const { state, sdk } = harness()
  sdk.friendService.getFriendByIds = async ids => ids.map(accountId => ({ accountId, alias: 'Local Alias' }))
  sdk.userService.getUserList = async ids => ids.map(accountId => ({ accountId, name: 'Profile Name' }))
  sdk.messageService.getMessageListEx = async () => ({ messages: [message()], hasMore: false })
  const session = state.session('p2p:peer')
  await state.openChat(session)
  assert.equal(session.messages[0].senderName, 'Local Alias')
  assert.equal(session.messages[0].senderAvatarName, 'Profile Name')
  sdk.friendService.emit('onFriendInfoChanged', { accountId: 'peer', alias: 'Updated Alias' })
  assert.equal(session.messages[0].senderName, 'Updated Alias')
  sdk.friendService.emit('onFriendDeleted', 'peer')
  assert.equal(session.messages[0].senderName, 'Profile Name')
})
test('消息模型使用原生群昵称与好友备注，自己忽略好友备注', () => {
  const { MessageModel } = harness()
  const model = new MessageModel(message({ conversationId: 'team:t' }))
  model.sender = { accountId: 'peer', name: 'Profile Name' }
  model.senderMember = { accountId: 'peer', teamNick: 'Team Name' }
  assert.equal(model.senderName, 'Team Name')
  model.senderFriend = { accountId: 'peer', alias: 'Local Alias' }
  assert.equal(model.senderName, 'Local Alias')
  model.message = { ...model.message, isSelf: true }
  assert.equal(model.senderName, 'Team Name')
  assert.equal(model.senderAvatarName, 'Profile Name')
})
test('查询期间发生好友备注回调时，旧查询不能覆盖新备注', async () => {
  const { state, sdk } = harness()
  let calls = 0, finish
  sdk.friendService.getFriendByIds = async ids => {
    calls++
    if (calls === 2) return await new Promise(resolve => { finish = resolve })
    return ids.map(accountId => ({ accountId, alias: calls === 1 ? 'Initial Alias' : 'Newest Alias' }))
  }
  sdk.messageService.getMessageListEx = async () => ({ messages: [message()], hasMore: false })
  const session = state.session('p2p:peer')
  const opening = state.openChat(session)
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(typeof finish, 'function')
  sdk.friendService.emit('onFriendInfoChanged', { accountId: 'peer', alias: 'Newest Alias' })
  finish([{ accountId: 'peer', alias: 'Stale Alias' }])
  await opening
  assert.equal(session.messages[0].senderName, 'Newest Alias')
})
test('身份回调同步更新搜索、引用和合并预览中的既有模型', () => {
  const { state, sdk, MessageModel } = harness()
  const session = state.session('p2p:peer')
  const origin = new MessageModel(message({ messageClientId: 'origin' }))
  const searched = new MessageModel(message({ messageClientId: 'searched' }))
  const merged = new MessageModel(message({ messageClientId: 'merged' }))
  const parent = new MessageModel(message({ messageClientId: 'parent', senderId: 'me', isSelf: true }))
  parent.reply = origin
  parent.mergeMessages = [merged]
  session.messages = [parent]; session.searchResults = [searched]
  sdk.userService.emit('onUserProfileChanged', [{ accountId: 'peer', name: 'Updated Profile' }])
  sdk.friendService.emit('onFriendInfoChanged', { accountId: 'peer', alias: 'Updated Alias' })
  for (const model of [origin, searched, merged]) {
    assert.equal(model.senderName, 'Updated Alias')
    assert.equal(model.senderAvatarName, 'Updated Profile')
  }
})
