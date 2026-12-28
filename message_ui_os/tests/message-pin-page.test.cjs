const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const tick = () => new Promise(resolve => setImmediate(resolve))
function deferred() { let resolve; const promise = new Promise(r => { resolve = r }); return { promise, resolve } }
function load(file, imports = {}) {
  const ctx = { exports: {}, require: () => imports }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets', file), 'utf8'), {
    compilerOptions: { target: 9, module: 1 }
  }).outputText, ctx)
  return ctx.exports
}
function nativeStack(entries, actions) {
  return { entries: entries.map(([name, param = {}]) => ({ name, param })),
    getAllPathName() { return this.entries.map(entry => entry.name) },
    getParamByIndex(index) { return this.entries[index].param },
    popToIndex(index) { actions.push(['pop', index]); this.entries.splice(index + 1) },
    removeByIndexes(indices) { actions.push(['remove', Array.from(indices)]); this.entries = this.entries.filter((_, index) => !indices.includes(index)) },
    replacePathByName(name, param) { actions.push(['replace', name, param]); this.entries.splice(-1, 1, { name, param }) },
    pushPathByName(name, param) { actions.push(['push', name, param]); this.entries.push({ name, param }) } }
}
function setup(entries = [['OsChat', { conversationId: 'same' }], ['OsContactInfo'], ['OsMessagePins']]) {
  let source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessagePinsPage.ets'), 'utf8')
  source = source.slice(source.indexOf('@ComponentV2'), source.indexOf('  @Builder private pinCard')) + '\n}'
  source = source.replace('@ComponentV2', '').replace('export struct MessagePinsPage', 'export class MessagePinsPage')
    .replace(/@Local\s*/g, '')
  let account = 'self'
  const actions = []
  const sdk = { loginService: { getLoginUser: () => account } }
  const { MessagePageTasks } = load('view/MessagePageTasks.ets')
  const { matchingChatIndex } = load('logic/MessageBehavior.ts')
  const RouteNames = { CHAT: 'OsChat', CONTACT_INFO: 'OsContactInfo', GROUP_PROFILE: 'OsGroupProfile' }
  class ChatRouteParams { constructor(conversationId, messageClientId) { Object.assign(this, { conversationId, messageClientId }) } }
  const { openLocatedChat } = load('navigation/MessageNavigation.ets', { RouteNames, ChatRouteParams, matchingChatIndex })
  const context = { openLocatedChat, exports: {}, ChatCore: { sdk }, ChatSession: class {}, MessagePins: class {}, NavPathStack: class {},
    MessageState: { shared: {} }, OsUiState: { shared: {} }, MessagePageTasks, matchingChatIndex,
    RouteNames, ChatRouteParams,
    $r: name => name }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const page = new context.exports.MessagePinsPage()
  page.getUIContext = () => ({ getPromptAction: () => ({ showToast: () => actions.push('toast') }) })
  page.session = { conversationId: 'same', anchorId: '' }
  page.pins = { show: async () => {}, hide: () => actions.push('unsubscribe'), modelFor: () => ({}), canUnpin: () => true, unpin: async () => true }
  page.stack = nativeStack(entries, actions)
  page.state = { locateMessage: async (session, id) => { session.anchorId = id } }
  const pin = { messageRefer: { messageClientId: 'm', conversationId: 'same' } }
  return { page, pin, actions, setAccount: value => { account = value } }
}

test('Mark list exposes a failed load for retry and releases subscriptions while hidden', async () => {
  const { page, actions } = setup()
  page.pins.show = async () => { throw Error('offline') }
  page.start(); await tick(); assert.equal(page.loading, false); assert.equal(page.failed, true)
  page.pins.show = async () => {}
  page.load(); await tick(); assert.equal(page.failed, false); assert.equal(page.loading, false)
  page.stop(); assert.deepEqual(actions, ['unsubscribe'])
})

test('locating a pinned message returns to the matching chat only after the anchor is available', async () => {
  const { page, pin, actions } = setup()
  page.start(); await tick(); page.locate(pin); await tick()
  assert.deepEqual(actions, [['pop', 0]])
  assert.equal(page.session.anchorId, 'm')
})

test('a delayed Pin locate cannot pop the next page after leaving or switching accounts', async () => {
  for (const mode of ['hide', 'account']) {
    const { page, pin, actions, setAccount } = setup(), pending = deferred()
    page.start(); await tick()
    page.state.locateMessage = async session => { await pending.promise; session.anchorId = 'm' }
    page.locate(pin)
    if (mode === 'hide') page.stop(); else setAccount('other')
    pending.resolve(); await tick()
    assert.ok(actions.every(action => !Array.isArray(action)), 'stale completion must not navigate')
  }
})

test('missing original message and denied unpin produce feedback without popping or optimistic deletion', async () => {
  const { page, pin, actions } = setup()
  page.start(); await tick()
  page.state.locateMessage = async () => {}
  page.locate(pin); await tick(); assert.deepEqual(actions, ['toast'])
  page.pins.unpin = async () => false
  page.unpin(pin); await tick(); assert.deepEqual(actions, ['toast', 'toast'])
})

test('group members to contact Mark replaces the different group chat and preserves the pin anchor', async () => {
  const { page, pin, actions } = setup([['Search'], ['OsChat', { conversationId: 'group:a' }], ['OsGroupInfo'], ['OsGroupMembers'], ['OsContactInfo', { accountId: 'b' }], ['OsMessagePins']])
  page.start(); await tick(); page.locate(pin); await tick()
  assert.deepEqual(page.stack.getAllPathName(), ['Search', 'OsChat'])
  assert.equal(page.stack.entries.at(-1).param.conversationId, 'same')
  assert.equal(page.stack.entries.at(-1).param.messageClientId, 'm')
  assert.equal(page.session.anchorId, 'm')
  assert.ok(actions.some(action => action[0] === 'replace'))
  assert.ok(!actions.some(action => action[0] === 'push'))
})
test('Mark reuses a matching chat anywhere in a legacy stack and removes all older chat subtrees', async () => {
  for (const conversations of [['old', 'same', 'other'], ['same', 'old'], ['old', 'same']]) {
    const entries = [['Search']]
    for (const conversationId of conversations) entries.push(['OsChat', { conversationId }], ['OldChild'])
    entries.push(['OsContactInfo'], ['OsMessagePins'])
    const { page, pin, actions } = setup(entries)
    const matching = page.stack.entries.find(entry => entry.name === 'OsChat' && entry.param.conversationId === 'same')
    page.start(); await tick(); page.locate(pin); await tick()
    assert.deepEqual(page.stack.getAllPathName(), ['Search', 'OsChat'])
    assert.equal(page.stack.entries.at(-1), matching, 'keep the existing native chat instance')
    assert.equal(page.session.anchorId, 'm')
    assert.ok(!actions.some(action => action[0] === 'push' || action[0] === 'replace'))
  }
})
test('Mark without any existing chat opens one chat carrying the located message anchor', async () => {
  const { page, pin } = setup([['OsContactInfo'], ['OsMessagePins']])
  page.start(); await tick(); page.locate(pin); await tick()
  const chats = page.stack.entries.filter(entry => entry.name === 'OsChat')
  assert.equal(chats.length, 1)
  assert.equal(chats[0].param.conversationId, 'same')
  assert.equal(chats[0].param.messageClientId, 'm')
})
