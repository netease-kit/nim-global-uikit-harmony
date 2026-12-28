const test = require('node:test')
const assert = require('node:assert/strict')
const { harness, message } = require('./state-harness.cjs')
const tick = () => new Promise(resolve => setImmediate(resolve))
async function pendingSend() {
  const h = harness(), session = h.state.session('p2p:peer')
  await h.state.openChat(session)
  let complete
  h.sdk.messageService.sendMessage = async native => new Promise(resolve => { complete = () => resolve({ message: native }) })
  session.updateDraft('first')
  const sending = h.state.sendText(session)
  await tick()
  return { ...h, session, sending, complete: () => complete() }
}
test('completion cannot erase a draft edited away and back to the same text', async () => {
  const h = await pendingSend()
  h.session.updateDraft('second'); h.session.updateDraft('first')
  h.complete(); assert.equal(await h.sending, true)
  assert.equal(h.session.draft, 'first')
})
test('completion preserves a newly chosen reply and an opened input panel', async () => {
  const h = await pendingSend()
  const next = new h.MessageModel(message({ messageClientId: 'new-reply' }))
  h.session.quote(next); h.session.panel = 2
  h.complete(); assert.equal(await h.sending, true)
  assert.equal(h.session.reply, next)
  assert.equal(h.session.panel, 2)
})
test('failed submission preserves draft and quote, duplicate submit sends once', async () => {
  const h = harness(), session = h.state.session('p2p:peer')
  await h.state.openChat(session)
  const quote = new h.MessageModel(message())
  session.quote(quote); session.updateDraft('retry me')
  let rejectSend, count = 0
  h.sdk.messageService.replyMessage = async () => new Promise((_, reject) => { count++; rejectSend = reject })
  const first = h.state.sendText(session); await tick()
  assert.equal(await h.state.sendText(session), false)
  rejectSend(new Error('offline')); assert.equal(await first, false)
  assert.equal(count, 1); assert.equal(session.draft, 'retry me'); assert.equal(session.reply, quote)
  assert.equal(session.sending, false)
})
test('successful unchanged submission clears only its own draft and quote', async () => {
  const h = harness(), session = h.state.session('p2p:peer')
  await h.state.openChat(session)
  const quote = new h.MessageModel(message()); let nativeReply
  h.sdk.messageService.replyMessage = async (native, original) => { nativeReply = original; return { message: native } }
  session.quote(quote); session.updateDraft('sent quote')
  assert.equal(await h.state.sendText(session), true)
  assert.equal(nativeReply, quote.message)
  assert.equal(session.draft, ''); assert.equal(session.reply, undefined)
})
test('a sent SDK thread reply immediately binds the original timeline model', async () => {
  const h = harness(), session = h.state.session('p2p:peer')
  const original = message({ messageClientId: 'original' })
  h.sdk.messageService.getMessageListEx = async () => ({ messages: [original], hasMore: false })
  await h.state.openChat(session)
  session.quote(session.messages[0]); session.updateDraft('reply')
  h.sdk.messageService.replyMessage = async native => ({ message: { ...native, conversationId: session.conversationId, threadReply: original } })
  assert.equal(await h.state.sendText(session), true)
  await tick()
  assert.equal(session.messages.find(m => m.message.messageClientId === 'sent').reply, session.messages[0])
})
test('legacy yxReplyMsg quotes hydrate through SDK refers and absent originals show unavailable', async () => {
  const h = harness(), session = h.state.session('p2p:peer')
  const original = message({ messageClientId: 'legacy-original' })
  const legacy = message({ messageClientId: 'legacy-reply', serverExtension: JSON.stringify({ yxReplyMsg: {
    idClient: 'legacy-original', idServer: 'server', from: 'peer', time: 150, to: 'p2p:peer', receiverId: 'me', scene: 1
  } }) })
  let refs
  h.sdk.messageService.getMessageListEx = async () => ({ messages: [legacy], hasMore: false })
  h.sdk.messageService.getMessageListByRefers = async r => { refs = r; return [original] }
  await h.state.openChat(session)
  assert.equal(refs[0].messageClientId, 'legacy-original')
  assert.equal(session.messages[0].reply.message, original)
  h.sdk.messageService.getMessageListByRefers = async () => []
  session.messages = []
  await h.state.openChat(session)
  assert.equal(session.messages[0].replyMissing, true)
})
test('send clears the composer immediately without waiting for the SDK request to settle', async () => {
  const h = harness(), session = h.state.session('p2p:peer')
  await h.state.openChat(session)
  let complete
  h.sdk.messageService.sendMessage = async native => new Promise(resolve => { complete = () => resolve({ message: native }) })
  session.updateDraft('9')
  const sending = h.state.sendText(session)
  assert.equal(session.draft, ''); assert.equal(session.mentions.length, 0)
  assert.equal(session.cursorPosition, 0); assert.equal(session.sending, true)
  session.updateDraft('9'); await tick()
  complete(); assert.equal(await sending, true)
  assert.equal(session.draft, '9', 'late completion must not erase newly typed input')
})
test('a failed send restores its cleared draft only while nothing new was typed', async () => {
  for (const typed of ['', 'next']) {
    const h = harness(), session = h.state.session('p2p:peer')
    await h.state.openChat(session)
    let rejectSend
    h.sdk.messageService.sendMessage = async () => new Promise((_, reject) => { rejectSend = reject })
    session.updateDraft('retry me')
    const sending = h.state.sendText(session)
    if (typed.length > 0) { session.updateDraft(typed) }
    await tick(); rejectSend(new Error('offline')); assert.equal(await sending, false)
    assert.equal(session.draft, typed.length > 0 ? typed : 'retry me')
  }
})
