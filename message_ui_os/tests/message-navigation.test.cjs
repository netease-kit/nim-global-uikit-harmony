const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const RouteNames = { CHAT: 'OsChat', CONTACT_INFO: 'OsContactInfo', GROUP_PROFILE: 'OsGroupProfile' }
class ChatRouteParams { constructor(conversationId, messageClientId = '') { Object.assign(this, { conversationId, messageClientId }) } }
function harness(entries) {
  let account = 'self'
  const core = { sdk: { loginService: { getLoginUser: () => account } } }
  const state = { locateMessage: async (session, id) => { session.anchorId = id } }
  const behavior = { exports: {} }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets/logic/MessageBehavior.ts'), 'utf8'), { compilerOptions: { module: 1 } }).outputText, behavior)
  const context = { exports: {}, ChatCore: core, require: () => ({ ChatCore: core, RouteNames, ChatRouteParams, MessageState: { shared: state }, matchingChatIndex: behavior.exports.matchingChatIndex }) }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets/navigation/MessageNavigation.ets'), 'utf8'), { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const stack = { entries: entries.map(([name, param = {}]) => ({ name, param })),
    getAllPathName() { return this.entries.map(entry => entry.name) },
    getParamByIndex(index) { return this.entries[index].param },
    popToIndex(index) { this.entries.splice(index + 1) },
    removeByIndexes(indices) { this.entries = this.entries.filter((_, index) => !indices.includes(index)) },
    replacePathByName(name, param) { this.entries.splice(-1, 1, { name, param }) },
    pushPathByName(name, param) { this.entries.push({ name, param }) } }
  return { stack, state, core, setAccount: value => account = value, ...context.exports }
}
test('search/shared media/shared files/media preview navigation replaces a different chat with an anchored destination', async () => {
  const h = harness([['Search'], [RouteNames.CONTACT_INFO], [RouteNames.CHAT, { conversationId: 'old' }], ['GroupMembers'], [RouteNames.CONTACT_INFO], ['Media']])
  await h.navigateToMessage(h.stack, { conversationId: 'new' }, 'message')
  assert.deepEqual(h.stack.getAllPathName(), ['Search', RouteNames.CHAT])
  assert.equal(h.stack.entries.at(-1).param.conversationId, 'new')
  assert.equal(h.stack.entries.at(-1).param.messageClientId, 'message')
})
test('message navigation keeps the matching native instance and anchor while removing legacy duplicate chat subtrees', async () => {
  const h = harness([['Search'], [RouteNames.CHAT, { conversationId: 'old' }], ['OldChild'], [RouteNames.CHAT, { conversationId: 'same' }], ['Media']])
  const matching = h.stack.entries[3], session = { conversationId: 'same' }
  await h.navigateToMessage(h.stack, session, 'message')
  assert.deepEqual(h.stack.getAllPathName(), ['Search', RouteNames.CHAT])
  assert.equal(h.stack.entries.at(-1), matching)
  assert.equal(session.anchorId, 'message')
})

for (const mode of ['clear', 'replace', 'push', 'account', 'sdk', 'destroy']) {
  test(`a delayed message locate cannot navigate after ${mode} invalidates its source`, async () => {
    const h = harness([[RouteNames.CHAT, { conversationId: 'same' }], ['Media', { conversationId: 'same' }]])
    let resolve
    h.state.locateMessage = () => new Promise(done => { resolve = done })
    const running = h.navigateToMessage(h.stack, { conversationId: 'same' }, 'message')
    if (mode === 'clear') h.stack.entries = []
    if (mode === 'replace') h.stack.entries[1] = { name: 'Media', param: { conversationId: 'same' } }
    if (mode === 'push') h.stack.pushPathByName('AnotherPage', {})
    if (mode === 'account') h.setAccount('other')
    if (mode === 'sdk') h.core.sdk = { loginService: { getLoginUser: () => 'self' } }
    if (mode === 'destroy') Object.defineProperty(h.core, 'sdk', { get() { throw Error('SDK destroyed') } })
    const before = h.stack.entries.slice()
    resolve(); await running
    assert.deepEqual(h.stack.entries, before, 'late completion must leave the current native stack untouched')
  })
}
