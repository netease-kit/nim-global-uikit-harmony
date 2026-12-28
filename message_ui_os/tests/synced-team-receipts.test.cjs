const test = require('node:test')
const assert = require('node:assert/strict')
const { harness, message } = require('./state-harness.cjs')
const tick = () => new Promise(resolve => setImmediate(resolve))
const own = overrides => message({ conversationId: 'team:g', isSelf: true, senderId: 'me', receiverId: 'g',
  messageConfig: { readReceiptEnabled: true }, ...overrides })
const receipt = (msg, readCount = 0) => ({ conversationId: msg.conversationId, messageClientId: msg.messageClientId,
  readCount, unreadCount: 9 - readCount })

test('a synced own group message loads its actual SDK receipt without reopening the page', async () => {
  const { state, sdk } = harness(); const session = state.session('team:g'); session.isGroup = true
  const incoming = own(); const result = receipt(incoming); const queries = []
  sdk.messageService.getTeamMessageReceipts = async messages => { queries.push(messages); return [result] }
  sdk.messageService.emit('onReceiveMessages', [incoming]); await tick()
  assert.equal(session.find('m').receipt, result)
  assert.equal(queries.length, 1); assert.equal(queries[0][0], incoming)
  assert.equal(session.find('m').message, incoming)
})

test('receipt queries exclude peers, disabled receipts, failed sends, p2p and unopened sessions', async () => {
  const { state, sdk } = harness(); state.session('team:g').isGroup = true; state.session('p2p:peer')
  const queries = []
  sdk.messageService.getTeamMessageReceipts = async messages => { queries.push(messages); return [] }
  sdk.messageService.emit('onReceiveMessages', [own({ messageClientId: 'peer', isSelf: false }),
    own({ messageClientId: 'disabled', messageConfig: {} }), own({ messageClientId: 'failed', sendingState: 2 }),
    own({ messageClientId: 'p2p', conversationId: 'p2p:peer' }), own({ messageClientId: 'closed', conversationId: 'team:closed' })])
  await tick(); assert.equal(queries.length, 0)
})

test('a real receipt notification received during the query wins over the older query result', async () => {
  const { state, sdk } = harness(); const session = state.session('team:g'); session.isGroup = true
  const incoming = own(); let complete
  sdk.messageService.getTeamMessageReceipts = () => new Promise(resolve => { complete = resolve })
  sdk.messageService.emit('onReceiveMessages', [incoming]); await tick()
  assert.equal(typeof complete, 'function')
  const latest = receipt(incoming, 5)
  sdk.messageService.emit('onReceiveTeamMessageReadReceipts', [latest])
  complete([receipt(incoming)]); await tick()
  assert.equal(session.find('m').receipt, latest)
})

test('a pending synced receipt is ignored after logout', async () => {
  const { state, sdk } = harness(); const session = state.session('team:g'); session.isGroup = true
  const incoming = own(); let complete
  sdk.messageService.getTeamMessageReceipts = () => new Promise(resolve => { complete = resolve })
  sdk.messageService.emit('onReceiveMessages', [incoming]); await tick()
  assert.equal(typeof complete, 'function'); state.detachSdk()
  complete([receipt(incoming)]); await tick()
  assert.equal(session.find('m')?.receipt, undefined)
})

test('receipts for paginated own group history use the same SDK query path', async () => {
  const { state, sdk, MessageModel } = harness(); const session = state.session('team:g'); session.isGroup = true
  session.upsert([new MessageModel(own({ messageClientId: 'latest', createTime: 200 }))]); session.hasMore = true
  const older = own({ messageClientId: 'older', createTime: 100 }); const result = receipt(older, 2)
  sdk.messageService.getMessageListEx = async () => ({ messages: [older], hasMore: false })
  sdk.messageService.getTeamMessageReceipts = async messages => { assert.deepEqual(messages, [older]); return [result] }
  await state.loadEarlier(session); await tick()
  assert.equal(session.find('older').receipt, result)
})

for (const olderFirst of [true, false]) {
  test(`the latest requested receipt wins when concurrent queries return ${olderFirst ? 'in order' : 'out of order'}`, async () => {
    const { state, sdk } = harness(); const session = state.session('team:g'); session.isGroup = true
    const incoming = own(); const queries = []
    sdk.messageService.getTeamMessageReceipts = () => new Promise(resolve => queries.push(resolve))
    sdk.messageService.emit('onReceiveMessages', [incoming]); await tick()
    const refresh = state.refreshReceipts(session); await tick()
    assert.equal(queries.length, 2)
    const latest = receipt(incoming, 5)
    if (olderFirst) { queries[0]([receipt(incoming)]); await tick(); queries[1]([latest]) }
    else { queries[1]([latest]); await tick(); queries[0]([receipt(incoming)]) }
    await refresh; await tick()
    assert.equal(session.find('m').receipt, latest)
  })
}

test('synced receipt queries respect the SDK batch limit and keep group boundaries', async () => {
  const { state, sdk } = harness()
  const first = state.session('team:g'); first.isGroup = true
  const second = state.session('team:h'); second.isGroup = true
  const messages = Array.from({ length: 51 }, (_, i) => own({ messageClientId: `m${i}` }))
  messages.push(own({ messageClientId: 'other', conversationId: 'team:h', receiverId: 'h' }))
  const batches = []
  sdk.messageService.getTeamMessageReceipts = async batch => { batches.push(batch); return batch.map(msg => receipt(msg)) }
  sdk.messageService.emit('onReceiveMessages', messages); await tick()
  assert.deepEqual(batches.map(batch => batch.length).sort((a, b) => a - b), [1, 1, 50])
  for (const batch of batches) assert.equal(new Set(batch.map(msg => msg.receiverId)).size, 1)
  for (const msg of messages) {
    const session = msg.conversationId === 'team:g' ? first : second
    assert.equal(session.find(msg.messageClientId).receipt.messageClientId, msg.messageClientId)
  }
})

test('a failed receipt query leaves the SDK message visible without invented receipt data', async () => {
  const { state, sdk } = harness(); const session = state.session('team:g'); session.isGroup = true
  sdk.messageService.getTeamMessageReceipts = async () => { throw new Error('offline') }
  const incoming = own(); sdk.messageService.emit('onReceiveMessages', [incoming]); await tick()
  assert.equal(session.find('m').message, incoming)
  assert.equal(session.find('m').receipt, undefined)
})
