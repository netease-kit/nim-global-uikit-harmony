const test = require('node:test')
const assert = require('node:assert/strict')
const { harness, message } = require('./state-harness.cjs')

function setup() {
  const x = harness()
  const session = x.state.session('p2p:peer')
  const model = new x.MessageModel(message())
  session.messages = [model]
  const own = { index: 19, operatorId: 'me', messageRefer: model.message, createTime: 1, serverExtension: '' }
  const peer = { ...own, operatorId: 'peer' }
  return { ...x, session, model, own, peer }
}

function notify(x, comment, operationType) {
  x.sdk.messageService.emit('onMessageQuickCommentNotification', { operationType, quickComment: comment })
}

test('removing the last own reaction trusts REMOVE while the local SDK delete is still pending', async () => {
  const x = setup()
  x.model.reactions = [x.own]
  let localComments = [x.own]
  let commitDelete
  let queries = 0
  let countAfterNotification = -1
  // The SDK emits REMOVE before its unawaited local delete has committed.
  x.sdk.messageService.removeQuickComment = async () => {
    new Promise(resolve => { commitDelete = () => { localComments = []; resolve() } })
    notify(x, x.own, 2)
    countAfterNotification = x.model.reactions.length
  }
  x.sdk.messageService.getQuickCommentList = async () => {
    queries++
    return { m: localComments.slice() }
  }

  assert.equal(await x.state.toggleReaction(x.session, x.model, 19), true)
  assert.equal(countAfterNotification, 0)
  assert.equal(x.session.find('m'), x.model)
  assert.equal(x.model.reactions.length, 0, 'an immediate stale local query must not resurrect the removed reaction')
  assert.equal(queries, 0)
  commitDelete()
  assert.equal(localComments.length, 0)
  assert.equal(x.model.reactions.length, 0)
})

test('removing self from a shared reaction preserves the other operator and clears hasSelf', async () => {
  const x = setup()
  x.model.reactions = [x.own, x.peer]
  x.sdk.messageService.removeQuickComment = async () => { notify(x, x.own, 2) }
  x.sdk.messageService.getQuickCommentList = async () => ({ m: [x.own, x.peer] })

  assert.equal(await x.state.toggleReaction(x.session, x.model, 19), true)
  assert.equal(x.model.reactions.length, 1)
  assert.equal(x.model.reactions[0].operatorId, 'peer')
  const summary = x.model.reactionCounts('me')[0]
  assert.equal(summary.count, 1)
  assert.equal(summary.hasSelf, false)
})

test('adding a peer reaction still queries the SDK and retains both operators', async () => {
  const x = setup()
  x.model.reactions = [x.peer]
  let queries = 0
  x.sdk.messageService.addQuickComment = async () => { notify(x, x.own, 1) }
  x.sdk.messageService.getQuickCommentList = async () => {
    queries++
    return { m: [x.own, x.peer] }
  }

  assert.equal(await x.state.toggleReaction(x.session, x.model, 19), true)
  assert.equal(queries, 1)
  assert.equal(x.model.reactions.length, 2)
  assert.equal(x.model.reactionCounts('me')[0].hasSelf, true)
})

test('failed removal leaves the existing reaction intact and exposes failure', async () => {
  const x = setup()
  x.model.reactions = [x.own]
  x.sdk.messageService.removeQuickComment = async () => { throw new Error('cloud removal failed') }

  assert.equal(await x.state.toggleReaction(x.session, x.model, 19), false)
  assert.equal(x.model.reactions.length, 1)
  assert.equal(x.model.reactions[0], x.own)
  assert.equal(x.session.actionFailed, true)
})

test('a query already pending at REMOVE cannot restore its stale reaction snapshot', async () => {
  const x = setup()
  x.model.reactions = [x.own]
  let finishQuery
  x.sdk.messageService.getQuickCommentList = () => new Promise(resolve => { finishQuery = resolve })
  const query = x.state.queryComments([x.model])
  x.sdk.messageService.removeQuickComment = async () => { notify(x, x.own, 2) }

  assert.equal(await x.state.toggleReaction(x.session, x.model, 19), true)
  finishQuery({ m: [x.own] })
  await query
  assert.equal(x.model.reactions.length, 0)
})

test('removal never fabricates a decrement without a real SDK notification', async () => {
  const x = setup()
  x.model.reactions = [x.own]
  x.sdk.messageService.removeQuickComment = async () => {}
  x.sdk.messageService.getQuickCommentList = async () => ({ m: [x.own] })

  assert.equal(await x.state.toggleReaction(x.session, x.model, 19), true)
  assert.equal(x.model.reactions.length, 1)
  notify(x, x.own, 2)
  assert.equal(x.model.reactions.length, 0)
})
