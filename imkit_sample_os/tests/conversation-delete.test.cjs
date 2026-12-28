const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/Index.ets'), 'utf8')
function page() {
  const start = source.indexOf('  private deleteConversation('), end = source.indexOf('\n  @Builder', start)
  const env = { exports: {}, AlertDialog: { show() {} }, $r: key => key }
  vm.runInNewContext(ts.transpileModule(`class Page { ${source.slice(start, end)} }; exports.Page = Page`, { compilerOptions: { target: 9, module: 1 } }).outputText, env)
  const value = new env.exports.Page(), calls = []
  Object.assign(value, { deleteSheetOpen: false, deleteTarget: undefined, conversations: { remove: m => { calls.push(m); return Promise.resolve() } }, action: p => p })
  return { value, calls }
}
test('requesting deletion only opens confirmation; cancel never deletes', () => {
  const { value, calls } = page(), model = { conversation: { conversationId: 'self|1|qa', name: 'QA' } }
  value.deleteConversation(model)
  assert.equal(value.deleteSheetOpen, true); assert.equal(value.deleteTarget, model); assert.equal(calls.length, 0)
  assert.equal(model.selected, true, 'the pending row stays highlighted behind the native mask')
  value.dismissDeleteConversation()
  assert.equal(value.deleteSheetOpen, false); assert.equal(value.deleteTarget, undefined)
  assert.equal(model.selected, false)
  assert.equal(value.deleteName, 'QA', 'retain outgoing sheet copy until its native animation finishes')
  value.confirmDeleteConversation(); assert.equal(calls.length, 0)
})
test('confirmation deletes the original selected model once; dismissing the sheet cannot delete', () => {
  const { value, calls } = page(), first = { conversation: { conversationId: 'first' } }, second = { conversation: { conversationId: 'second' } }
  value.deleteConversation(first); value.dismissDeleteConversation()
  value.deleteConversation(second); value.confirmDeleteConversation(); value.confirmDeleteConversation(); value.dismissDeleteConversation()
  assert.deepEqual(calls, [second]); assert.equal(value.deleteSheetOpen, false); assert.equal(value.deleteTarget, undefined)
})
test('a second request cannot replace the target of an already visible confirmation', () => {
  const { value, calls } = page(), first = { conversation: { conversationId: 'first' } }, second = { conversation: { conversationId: 'second' } }
  value.deleteConversation(first); value.deleteConversation(second); value.confirmDeleteConversation()
  assert.deepEqual(calls, [first]); assert.equal(first.selected, false); assert.equal(second.selected, undefined)
})
