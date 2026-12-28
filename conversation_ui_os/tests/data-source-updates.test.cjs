const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function load() {
  const c = { exports: {}, DataOperationType: { ADD: 'add', DELETE: 'delete', EXCHANGE: 'exchange', MOVE: 'move', CHANGE: 'change', RELOAD: 'reload' } }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets/model/ConversationDataSource.ets'), 'utf8'),
    { compilerOptions: { target: 9, module: 1 } }).outputText, c)
  return c.exports.ConversationDataSource
}
const rows = ids => ids.map(id => ({ conversation: { conversationId: id } }))
function listener() {
  const calls = []
  return { calls, onDataReloaded: () => calls.push(['reload']), onDatasetChange: ops => calls.push(['dataset', ops]) }
}
test('first page and any structural change use the same dataset-change RELOAD interface', () => {
  const Source = load(), source = new Source(), listener1 = listener()
  source.registerDataChangeListener(listener1)
  source.update(rows(['a', 'b', 'c'])); assert.equal(listener1.calls[0][0], 'dataset'); assert.deepEqual(JSON.parse(JSON.stringify(listener1.calls[0][1])), [{ type: 'reload' }])
  listener1.calls.length = 0
  source.update(rows(['a', 'b', 'c', 'd'])); assert.deepEqual(JSON.parse(JSON.stringify(listener1.calls[0][1])), [{ type: 'reload' }])
  listener1.calls.length = 0
  source.update(rows(['a', 'c', 'd'])); assert.deepEqual(JSON.parse(JSON.stringify(listener1.calls[0][1])), [{ type: 'reload' }])
})
test('content-only updates keep child rows and notify nothing', () => {
  const Source = load(), source = new Source(), listener1 = listener()
  source.registerDataChangeListener(listener1)
  source.update(rows(['a', 'b'])); listener1.calls.length = 0
  source.update([{ conversation: { conversationId: 'a', lastMessage: 1 } }, { conversation: { conversationId: 'b' } }])
  assert.equal(listener1.calls.length, 0)
  source.update(rows(['a', 'b'])); assert.equal(listener1.calls.length, 0)
})
test('pinning and unpinning emit one MOVE instead of reloading the whole list', () => {
  const Source = load(), source = new Source(), listener1 = listener()
  source.registerDataChangeListener(listener1)
  source.update(rows(['a', 'b', 'c', 'd'])); listener1.calls.length = 0
  source.update(rows(['d', 'a', 'b', 'c']))
  assert.equal(listener1.calls.length, 1)
  assert.equal(listener1.calls[0][0], 'dataset')
  assert.deepEqual(JSON.parse(JSON.stringify(listener1.calls[0][1])), [{ type: 'move', index: { from: 3, to: 0 } }])
  listener1.calls.length = 0
  source.update(rows(['a', 'b', 'c', 'd']))
  assert.deepEqual(JSON.parse(JSON.stringify(listener1.calls[0][1])), [{ type: 'move', index: { from: 0, to: 3 } }])
})
test('a reorder that cannot be expressed as one move still reloads, and so does a search filter change', () => {
  const Source = load(), source = new Source(), listener1 = listener()
  source.registerDataChangeListener(listener1)
  source.update(rows(['a', 'b', 'c', 'd'])); listener1.calls.length = 0
  source.update(rows(['b', 'a', 'd', 'c']))
  assert.equal(listener1.calls[0][0], 'dataset')
  assert.deepEqual(JSON.parse(JSON.stringify(listener1.calls[0][1])), [{ type: 'reload' }])
  listener1.calls.length = 0
  source.update(rows(['a', 'c'])); assert.deepEqual(JSON.parse(JSON.stringify(listener1.calls[0][1])), [{ type: 'reload' }])
})
test('unregistered listeners stop receiving moves', () => {
  const Source = load(), source = new Source(), listener1 = listener()
  source.registerDataChangeListener(listener1)
  source.update(rows(['a', 'b'])); source.unregisterDataChangeListener(listener1); listener1.calls.length = 0
  source.update(rows(['b', 'a'])); assert.equal(listener1.calls.length, 0)
  assert.equal(source.totalCount(), 2)
})
