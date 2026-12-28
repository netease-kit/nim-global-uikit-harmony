const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const context = { exports: {}, require: () => ({}) }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,
  '../src/main/ets/view/SavedContent.ets'), 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, context)
const { openSavedContent, resolveSavedContent } = context.exports
const model = (id, type, conversationId = 'c') => ({ message: { messageClientId: id, messageType: type, conversationId }, mergeMessages: [] })
test('saved voice, file and location invoke their existing platform action with the original model', async () => {
  const calls = []
  const hooks = { playAudio: async m => calls.push(['audio', m]), openFile: async m => calls.push(['file', m]),
    openLocation: async m => calls.push(['location', m]) }
  for (const [type, action] of [[2, 'audio'], [6, 'file'], [4, 'location']]) {
    const native = model(action, type)
    assert.equal(await openSavedContent(native, hooks, () => assert.fail('media route'), () => assert.fail('merge route')), true)
    assert.equal(calls.at(-1)[0], action)
    assert.equal(calls.at(-1)[1], native)
  }
})
test('saved images and videos route to media preview without resolving the original timeline', async () => {
  for (const type of [1, 3]) {
    const native = model('saved', type); let selected
    assert.equal(await openSavedContent(native, {}, m => { selected = m }, () => assert.fail('merge')), true)
    assert.equal(selected, native)
  }
})
test('saved merge uses the existing detail route and missing platform capabilities do not fake success', async () => {
  const merged = model('merge', 100); merged.merge = { depth: 1 }; let selected
  assert.equal(await openSavedContent(merged, {}, () => assert.fail('media'), m => { selected = m }), true)
  assert.equal(selected, merged)
  assert.equal(await openSavedContent(model('voice', 2), {}, () => {}, () => {}), false)
  assert.equal(await openSavedContent(model('text', 0), {}, () => {}, () => {}), false)
})
test('real content action failures propagate so the page can display its failure state', async () => {
  await assert.rejects(openSavedContent(model('file', 6), { openFile: async () => { throw Error('missing attachment') } },
    () => {}, () => {}), /missing attachment/)
})
test('saved fallback returns the original retained SDK model after the source has left the timeline', () => {
  const saved = model('photo', 1)
  const session = { conversationId: 'c', find: () => undefined }
  assert.equal(resolveSavedContent(session, [{ message: saved }], 'photo'), saved)
  assert.equal(resolveSavedContent(session, [{ message: model('photo', 1, 'other') }], 'photo'), undefined)
  assert.equal(resolveSavedContent(session, [{ message: saved }], 'missing'), undefined)
})
test('nested saved merges keep their original models and another conversation cannot supply a fallback', () => {
  const top = model('top', 100); const nested = model('nested', 100, 'origin'); const image = model('image', 1, 'origin')
  top.mergeMessages.push(nested); nested.mergeMessages.push(image)
  const session = { conversationId: 'c', find: () => undefined }
  assert.equal(resolveSavedContent(session, [{ message: top }], 'image'), image)
  assert.equal(resolveSavedContent({ ...session, conversationId: 'other' }, [{ message: top }], 'image'), undefined)
})
test('an existing live timeline model takes precedence over the saved fallback', () => {
  const live = model('same', 1); const saved = model('same', 1)
  assert.equal(resolveSavedContent({ conversationId: 'c', find: () => live }, [{ message: saved }], 'same'), live)
})

const { harness, message } = require('./state-harness.cjs')
const pageSource = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/SavedItemsPage.ets'), 'utf8')
const nameExpression = pageSource.match(/Text\((.*?) \|\| \$r\('app.string.os_msg_saved_message'\)\)/)[1]
function displayedSender(item) {
  return vm.runInNewContext(nameExpression, { item, savedSenderName: context.exports.savedSenderName }) || ''
}
function savedItem(native, snapshot = 'Persisted Name') {
  return { message: native, collection: { collectionData: JSON.stringify({ message: 'original serialization', senderName: snapshot }) } }
}
test('saved sender display always preserves the actual SDK entity priority, including a legitimate name equal to its ID', () => {
  const { MessageModel } = harness()
  for (const identity of [
    { sender: { accountId: 'peer', name: 'Current Profile' } },
    { senderFriend: { accountId: 'peer', alias: 'Current Alias' } },
    { senderMember: { accountId: 'peer', teamNick: 'Current Team Name' } },
    { sender: { accountId: 'peer', name: 'peer' } },
    { senderFriend: { accountId: 'peer', alias: 'peer' } },
    { senderMember: { accountId: 'peer', teamNick: 'peer' } },
    { sender: { accountId: 'peer' } }
  ]) {
    const native = Object.assign(new MessageModel(message()), identity)
    const saved = savedItem(native)
    assert.equal(displayedSender(saved), native.senderName)
    assert.equal(saved.message, native)
  }
})
test('saved sender display reads a persisted name only when native identities are absent and the current name is the raw ID or empty', () => {
  const { MessageModel } = harness(); const native = new MessageModel(message())
  assert.equal(native.senderName, native.message.senderId)
  const saved = savedItem(native, '180-专员客服')
  assert.equal(displayedSender(saved), '180-专员客服')
  assert.equal(saved.message, native)
  assert.equal(native.sender, undefined); assert.equal(native.senderFriend, undefined); assert.equal(native.senderMember, undefined)
  assert.equal(displayedSender(savedItem({ message: { senderId: 'peer' }, senderName: '' }, 'Persisted Empty Fallback')), 'Persisted Empty Fallback')
})
test('saved sender display switches back to the current SDK name as soon as the original Model gets identity data', () => {
  const { MessageModel } = harness(); const native = new MessageModel(message()); const saved = savedItem(native)
  assert.equal(displayedSender(saved), 'Persisted Name')
  native.sender = { accountId: 'peer', name: 'Newest SDK Name' }
  assert.equal(displayedSender(saved), 'Newest SDK Name')
  native.senderFriend = { accountId: 'peer', alias: 'Newest SDK Alias' }
  assert.equal(displayedSender(saved), 'Newest SDK Alias')
  assert.equal(saved.message, native)
})
test('bad saved JSON, nonstring or empty names safely preserve the native fallback without changing the collection', () => {
  const { MessageModel } = harness(); const native = new MessageModel(message())
  for (const raw of ['{bad', 'null', '[]', '{}', '{"senderName":42}', '{"senderName":null}', '{"senderName":""}', '{"senderName":"  "}']) {
    const saved = { message: native, collection: { collectionData: raw } }
    assert.equal(displayedSender(saved), native.senderName)
    assert.equal(saved.collection.collectionData, raw); assert.equal(saved.message, native)
  }
})
test('a saved card without a message keeps its existing unavailable state even if the snapshot contains a name', () => {
  const saved = savedItem(undefined)
  assert.equal(displayedSender(saved), '')
  assert.equal(saved.message, undefined)
  assert.match(pageSource, /os_msg_saved_unavailable/)
})
test('saved sender display preserves an existing non-ID presentation and the original SDK objects', () => {
  const nativeMessage = { senderId: 'peer', messageClientId: 'original' }
  const native = { message: nativeMessage, senderName: 'Existing Presentation' }
  const saved = savedItem(native); const collection = saved.collection; const raw = collection.collectionData
  assert.equal(displayedSender(saved), 'Existing Presentation')
  assert.equal(saved.message, native); assert.equal(native.message, nativeMessage); assert.equal(saved.collection, collection)
  assert.equal(collection.collectionData, raw)
})
