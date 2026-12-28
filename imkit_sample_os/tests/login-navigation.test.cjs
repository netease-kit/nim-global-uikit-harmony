const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')

function page(names, pending = '') {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/Index.ets'), 'utf8')
  const begin = source.indexOf('  onSessionReady()')
  const end = source.indexOf("  @Monitor('login.kicked')", begin)
  const events = []
  const context = { exports: {}, getContext: () => ({}), ConversationMentions: { shared: { attach() {}, detach() {} } }, console: { info() {} },
    RouteNames: {},
    ContactState: { shared: { attach() { events.push('contacts') }, detach() {} } },
    openChatDestination: (stack, id) => { events.push('open:' + id); stack.names.push('OsChat') } }
  vm.runInNewContext(ts.transpileModule('class Page {' + source.slice(begin, end) + '}; exports.Page = Page',
    { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  const instance = new context.exports.Page()
  const deletionBegin = source.indexOf('  private deleteConversation(')
  const deletionEnd = source.indexOf('\n  @Builder', deletionBegin)
  const deletionContext = { exports: {} }
  vm.runInNewContext(ts.transpileModule('class Deletion {' + source.slice(deletionBegin, deletionEnd) + '}; exports.Deletion = Deletion',
    { compilerOptions: { target: 9, module: 1 } }).outputText, deletionContext)
  instance.dismissDeleteConversation = deletionContext.exports.Deletion.prototype.dismissDeleteConversation
  const stack = { names: [...names], getAllPathName() { return [...this.names] },
    clear(animated) { events.push(['clear', animated]); this.names = [] } }
  Object.assign(instance, { session: { ready: true, accountId: 'self', busy: true }, pathStack: stack,
    conversations: { attach() { events.push('conversations') }, detach() {} },
    application: { pendingAccountId: 'self', pendingConversationId: pending },
    tabsController: { changeIndex() {} }, surface: { reset() {} } })
  return { instance, stack, events }
}

test('ready attaches startup without requiring authentication routes on the stack', () => {
  const h = page([])
  h.instance.onSessionReady()
  assert.deepEqual(h.stack.names, [])
  assert.equal(h.events.some(event => Array.isArray(event) && event[0] === 'clear'), false)
  assert.equal(h.instance.session.busy, true)
})

test('a notification opens its destination after authentication succeeds', () => {
  const h = page([], 'qa-chat')
  h.instance.onSessionReady()
  assert.deepEqual(h.stack.names, ['OsChat'])
  assert.equal(h.instance.application.pendingConversationId, '')
  assert.equal(h.events.at(-1), 'open:qa-chat')
})

test('further ready notifications preserve a live chat and its profile route', () => {
  const h = page(['OsChat', 'OsContactInfo'])
  h.instance.onSessionReady()
  h.instance.onSessionReady()
  assert.deepEqual(h.stack.names, ['OsChat', 'OsContactInfo'])
  assert.equal(h.events.some(event => Array.isArray(event) && event[0] === 'clear'), false)
})

test('invalidating a session still removes every protected route', () => {
  const h = page(['OsChat', 'OsGroupInfo'])
  h.instance.deleteSheetOpen = true
  h.instance.deleteTarget = { conversation: { conversationId: 'pending' } }
  h.instance.session.ready = false
  h.instance.onSessionReady()
  assert.deepEqual(h.stack.names, [])
  assert.equal(h.instance.deleteSheetOpen, false)
  assert.equal(h.instance.deleteTarget, undefined)
})
