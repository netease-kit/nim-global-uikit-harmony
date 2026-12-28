const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const routes = { CHAT: 'OsChat', CONTACT_INFO: 'OsContactInfo', GROUP_PROFILE: 'OsGroupProfile', GROUP_INFO: 'OsGroupInfo', MESSAGE_PINS: 'OsMessagePins' }
class ChatRouteParams { constructor(conversationId) { this.conversationId = conversationId } }
class ContactRouteParams { constructor(accountId = '', teamId = '') { this.accountId = accountId; this.teamId = teamId } }
function compile(source, globals = {}) {
  const context = { exports: {}, require: () => ({ RouteNames: routes, ChatRouteParams, ContactRouteParams }), $r: key => key, ...globals }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  return context.exports
}
function nativeStack(entries) {
  return { entries: entries.map(([name, param = {}]) => ({ name, param })),
    getAllPathName() { return this.entries.map(e => e.name) },
    getParamByIndex(i) { return this.entries[i].param },
    removeByIndexes(indices) { this.entries = this.entries.filter((_, i) => !indices.includes(i)) },
    popToIndex(i) { this.entries.splice(i + 1) },
    moveIndexToTop(i) { this.entries.push(this.entries.splice(i, 1)[0]) },
    replacePathByName(name, param) { this.entries.splice(-1, 1, { name, param }) },
    pushPathByName(name, param) { this.entries.push({ name, param }) } }
}
const navigation = () => compile(fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ProfileNavigation.ets'), 'utf8'))
test('Message on a profile returns to the existing same conversation without a chat/profile cycle', () => {
  const stack = nativeStack([[routes.CHAT, { conversationId: 'p2p:a' }], [routes.CONTACT_INFO, { accountId: 'a' }]])
  assert.equal(typeof navigation().openProfileChat, 'function')
  for (let i = 0; i < 3; i++) {
    navigation().openProfileChat(stack, 'p2p:a')
    assert.deepEqual(stack.getAllPathName(), [routes.CHAT])
    stack.pushPathByName(routes.CONTACT_INFO, { accountId: 'a' })
  }
})
test('opening a different chat removes the old chat and all its stale descendants', () => {
  const stack = nativeStack([['Search'], [routes.CHAT, { conversationId: 'team:g' }], [routes.GROUP_INFO], ['Members'], [routes.CONTACT_INFO, { accountId: 'b' }]])
  assert.equal(typeof navigation().openProfileChat, 'function')
  navigation().openProfileChat(stack, 'p2p:b')
  assert.deepEqual(stack.getAllPathName(), ['Search', routes.CHAT])
  assert.equal(stack.entries[1].param.conversationId, 'p2p:b')
  assert.ok(stack.entries[1].param instanceof ChatRouteParams)
})
test('an external contact keeps its natural back destination when opening its first chat', () => {
  const stack = nativeStack([['Search'], [routes.CONTACT_INFO, { accountId: 'a' }]])
  assert.equal(typeof navigation().openProfileChat, 'function')
  navigation().openProfileChat(stack, 'p2p:a')
  assert.deepEqual(stack.getAllPathName(), ['Search', routes.CONTACT_INFO, routes.CHAT])
})
test('opening a new profile removes the previous card while preserving the current chat', () => {
  const stack = nativeStack([[routes.CONTACT_INFO, { accountId: 'a' }], [routes.CHAT, { conversationId: 'p2p:a' }]])
  assert.equal(typeof navigation().openContactProfile, 'function')
  navigation().openContactProfile(stack, routes.GROUP_PROFILE, new ContactRouteParams('', 'g'))
  assert.deepEqual(stack.getAllPathName(), [routes.CHAT, routes.GROUP_PROFILE])
  assert.equal(stack.entries[1].param.teamId, 'g')
})
function chatHarness() {
  const source = fs.readFileSync(path.join(__dirname, '../../message_ui_os/src/main/ets/pages/ChatPage.ets'), 'utf8')
  const methods = source.slice(source.indexOf('  private openInfo('), source.indexOf('  private openMessage('))
  const capabilities = { callsEnabled: true, onCall: (...args) => calls.push(args) }, calls = []
  const { Page } = compile(`export class Page { session; stack; dismissInput() {} ${methods} }`, {
    RouteNames: routes, MessageContactParams: ContactRouteParams, OsCapabilities: capabilities,
    ChatCore: { sdk: { conversationIdUtil: { parseConversationTargetId: id => id.split('|').pop() } } }
  })
  const page = new Page()
  page.stack = nativeStack([])
  page.session = { conversationId: 'self|1|a', isGroup: false, isFriend: true, inputAllowed: true, peer: { accountId: 'a' } }
  return { page, capabilities, calls, source }
}
test('group avatar/name and more open the same settings destination; P2P still opens the shared person profile', () => {
  const h = chatHarness()
  h.page.openInfo(); assert.equal(h.page.stack.entries.at(-1).name, routes.CONTACT_INFO)
  h.page.session.isGroup = true; h.page.session.conversationId = 'self|2|g'
  h.page.openInfo(); assert.equal(h.page.stack.entries.at(-1).name, routes.GROUP_INFO)
  assert.equal(h.page.stack.entries.at(-1).param.teamId, 'g')
  h.page.openGroupSettings(); assert.equal(h.page.stack.entries.at(-1).name, routes.GROUP_INFO)
})
test('header voice/video callbacks respect friend, input, group and installed capability gates', () => {
  const h = chatHarness()
  assert.equal(typeof h.page.callAllowed, 'function')
  h.page.startCall(false); h.page.startCall(true)
  assert.deepEqual(h.calls, [['a', false], ['a', true]])
  for (const field of ['isFriend', 'inputAllowed']) {
    h.page.session[field] = false; assert.equal(h.page.callAllowed(), false); h.page.startCall(true); h.page.session[field] = true
  }
  h.page.session.isGroup = true; h.page.startCall(true); h.page.session.isGroup = false
  h.capabilities.callsEnabled = false; h.page.startCall(false); h.capabilities.callsEnabled = true
  h.capabilities.onCall = undefined; assert.equal(h.page.callAllowed(), false); h.page.startCall(false)
  assert.equal(h.calls.length, 2)
  assert.match(h.source, /buttonEnabled: this\.callAllowed\(\)/)
})
test('contact Mark uses ChatRouteParams and the cancelled settings route/source/export are removed', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/ContactProfilePage.ets'), 'utf8')
  assert.match(source, /os_profile_pinned_messages[\s\S]*?RouteNames\.MESSAGE_PINS/)
  assert.ok(!source.includes('title: this.state.name'))
  const methods = source.slice(source.indexOf('  private open(route:'), source.indexOf('  private confirmDelete('))
  const core = { sdk: { conversationIdUtil: { p2pConversationId: id => 'p2p:' + id } } }
  const { Page } = compile(`export class Page { accountId='a'; isFriend=true; pathStack; ${methods} }`, { ChatCore: core, ChatRouteParams, RouteNames: routes, openProfileChat: navigation().openProfileChat })
  const page = new Page(); page.pathStack = nativeStack([]); page.open(routes.MESSAGE_PINS)
  assert.ok(page.pathStack.entries[0].param instanceof ChatRouteParams)
  assert.equal(page.pathStack.entries[0].param.conversationId, 'p2p:a')
  const routeMap = fs.readFileSync(path.join(__dirname, '../src/main/resources/base/profile/route_map.json'), 'utf8')
  assert.ok(!routeMap.includes('OsChatSettings'))
  for (const file of ['../src/main/ets/pages/ChatSettingsPage.ets', '../src/main/ets/view/ConversationSettings.ets']) assert.equal(fs.existsSync(path.join(__dirname, file)), false)
  assert.ok(!fs.readFileSync(path.join(__dirname, '../Index.ets'), 'utf8').includes('ChatSettings'))
})

test('the same card reuses its native destination instance instead of creating another card', () => {
  const stack = nativeStack([[routes.CONTACT_INFO, { accountId: 'a' }], [routes.CHAT, { conversationId: 'p2p:a' }]])
  const card = stack.entries[0]
  navigation().openContactProfile(stack, routes.CONTACT_INFO, new ContactRouteParams('a'))
  assert.equal(stack.entries.at(-1), card)
  const h = chatHarness(); h.page.stack = stack
  const previous = stack.entries.at(-1)
  h.page.openInfo()
  assert.equal(stack.entries.at(-1), previous)
})
test('group Open uses the profile chat reuse path and preserves its existing group conversation', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
  const methods = source.slice(source.indexOf('  private openTeam('), source.indexOf('  private async joinPublicTeam('))
  const { Page } = compile(`export class Page { pathStack; state; teamId='g'; ${methods} }`, {
    openProfileChat: navigation().openProfileChat, openContactProfile: navigation().openContactProfile,
    teamConversationId: id => 'team:' + id, RouteNames: routes, ChatRouteParams, ContactRouteParams
  })
  const page = new Page(); page.pathStack = nativeStack([[routes.CHAT, { conversationId: 'team:g' }], [routes.GROUP_PROFILE, { teamId: 'g' }]])
  page.state = { team: () => ({ teamId: 'g', isValidTeam: true }) }
  page.openJoinedTeam()
  assert.deepEqual(page.pathStack.getAllPathName(), [routes.CHAT])
})

test('profile Message finds a same conversation anywhere and normalizes old multiple-chat subtrees', () => {
  for (const ids of [['old', 'p2p:a', 'other'], ['p2p:a', 'old'], ['old', 'p2p:a']]) {
    const entries = [['Search']]
    for (const conversationId of ids) entries.push([routes.CHAT, { conversationId }], ['OldChild'])
    entries.push([routes.CONTACT_INFO, { accountId: 'a' }])
    const stack = nativeStack(entries)
    const same = stack.entries.find(entry => entry.name === routes.CHAT && entry.param.conversationId === 'p2p:a')
    navigation().openProfileChat(stack, 'p2p:a')
    assert.deepEqual(stack.getAllPathName(), ['Search', routes.CHAT])
    assert.equal(stack.entries.at(-1), same)
  }
})
test('profile Message replaces the oldest legacy chat when there is no matching chat', () => {
  const stack = nativeStack([['Search'], [routes.CONTACT_INFO, { accountId: 'old' }], [routes.CHAT, { conversationId: 'old' }], ['OldChild'], [routes.CHAT, { conversationId: 'other' }], [routes.CONTACT_INFO, { accountId: 'a' }]])
  navigation().openProfileChat(stack, 'p2p:a')
  assert.deepEqual(stack.getAllPathName(), ['Search', routes.CHAT])
  assert.equal(stack.entries.at(-1).param.conversationId, 'p2p:a')
})

test('a cold peer header opens its stable conversation target while calls remain disabled', () => {
  const h = chatHarness(); h.page.session.peer = undefined
  h.page.openInfo()
  assert.equal(h.page.stack.entries.at(-1).param.accountId, 'a')
  assert.equal(h.page.callAllowed(), false)
  h.page.startCall(false); assert.equal(h.calls.length, 0)
})

test('profile entry keeps only the last same-identity card from a legacy duplicate stack', () => {
  for (const route of [routes.CONTACT_INFO, routes.GROUP_PROFILE]) {
    const params = route === routes.CONTACT_INFO ? new ContactRouteParams('a') : new ContactRouteParams('', 'g')
    const stack = nativeStack([[route, params], [routes.CHAT, { conversationId: 'same' }], [route, params]])
    const lastCard = stack.entries.at(-1)
    navigation().openContactProfile(stack, route, params)
    assert.deepEqual(stack.getAllPathName(), [routes.CHAT, route])
    assert.equal(stack.entries.at(-1), lastCard)
  }
})
test('P2P identity entry removes duplicate legacy person cards while retaining one native card', () => {
  const h = chatHarness(), params = new ContactRouteParams('a'), route = routes.CONTACT_INFO
  h.page.stack = nativeStack([[route, params], [routes.CHAT, { conversationId: h.page.session.conversationId }], [route, params]])
  const lastCard = h.page.stack.entries.at(-1)
  h.page.openInfo()
  assert.deepEqual(h.page.stack.getAllPathName(), [routes.CHAT, route])
  assert.equal(h.page.stack.entries.at(-1), lastCard)
})
