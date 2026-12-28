const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')
function compile(source, globals = {}) {
  const context = { exports: {}, $r: key => key, ...globals }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  return context.exports
}
const { resolveContactOnline } = compile(read('contact_ui_os/src/main/ets/view/ContactPresence.ets'), { require: () => ({}) })
const enums = { V2NIM_CONVERSATION_TYPE_P2P: 1, V2NIM_CONVERSATION_TYPE_TEAM: 2, V2NIM_CONVERSATION_TYPE_SUPER_TEAM: 3 }
function balanced(source, start, open, close) {
  let depth = 0, quote = ''
  for (let i = start; i < source.length; i++) {
    const c = source[i]
    if (quote) { if (c === quote && source[i - 1] !== '\\') quote = ''; continue }
    if (c === '"' || c === "'" || c === '`') { quote = c; continue }
    if (c === open) depth++
    if (c === close && --depth < 0) throw Error('bad extraction')
    if (c === close && depth === 0) return i + 1
  }
  throw Error('unterminated native builder fragment')
}
function props(file, marker, component, page, globals = {}) {
  const source = read(file), start = source.indexOf(marker)
  assert.ok(start >= 0, marker)
  const open = source.indexOf('(', start), end = balanced(source, open, '(', ')')
  const { render } = compile(`export function render() { return ${source.slice(start, end)} }`, {
    [component]: value => value, ...globals
  })
  return render.call(page)
}
const onlineStatus = id => ({ accountId: id, publishTime: 1, statusType: 1, serverExtension: '{"online":[16]}' })
const offlineStatus = id => ({ accountId: id, publishTime: 1, statusType: 1, serverExtension: '{"online":[]}' })
const statuses = [onlineStatus('online'), offlineStatus('offline')]
function personPage() {
  return { accountId: '', query: '', contacts: { userStatuses: statuses },
    state: { userStatuses: statuses, currentAccountId: 'self', name: id => id, avatarName: id => id, avatar: () => '', user: () => ({}) },
    mentions: { ids: [] }, ui: { direction: 0 } }
}
function dot(avatarProps) {
  const source = read('chat_core_os/src/main/ets/view/OsAvatar.ets')
  const start = source.indexOf('      if (this.online'), open = source.indexOf('{', start)
  const end = balanced(source, open, '{', '}'), records = []
  const chain = new Proxy({}, { get: (_, method) => (...args) => { if (method === 'backgroundColor') records.push(args[0]); return chain } })
  const { render } = compile(`export function render(){ ${source.slice(start, end)} }`, {
    Blank: () => chain, HitTestMode: { None: 0 }
  })
  render.call({ avatarSize: 40, onlineBorderColor: 'border', onlineColor: 'app.color.os_online', online: false, offline: false, ...avatarProps })
  return records
}
test('the native avatar builder paints green online, gray offline, and no marker for unknown', () => {
  for (const [value, expected] of [[true, ['app.color.os_online']], [false, ['app.color.os_offline']], [undefined, []]]) {
    assert.deepEqual(dot({ online: value === true, offline: value === false }), expected)
  }
})
test('the avatar online marker honors an explicit dot color for the chat header', () => {
  assert.deepEqual(dot({ online: true, offline: false, onlineColor: 'app.color.os_link' }), ['app.color.os_link'])
})
test('the single chat header shows online as green, typing as blue, and keeps the title to one line', () => {
  const source = read('message_ui_os/src/main/ets/pages/ChatPage.ets')
  const start = source.indexOf('  private header()'), end = source.indexOf('  private selectionHeader()', start)
  const header = source.slice(start, end)
  assert.match(header, /online:\s*this\.session\.online \|\| this\.session\.typing/)
  assert.match(header, /onlineColor:\s*this\.session\.typing \? \$r\('app\.color\.os_link'\) : \$r\('app\.color\.os_online'\)/)
  assert.doesNotMatch(header, /os_msg_online/)
  assert.doesNotMatch(header, /os_msg_typing/)
  assert.match(header, /Text\(this\.session\.title\)[^]*?\.maxLines\(1\)/)
})
test('the real contact list and profile projections forward explicit offline without treating unknown as offline', () => {
  const page = personPage()
  for (const [id, expected] of [['online', 'app.color.os_online'], ['offline', 'app.color.os_offline'], ['unknown', undefined]]) {
    page.accountId = id
    const list = props('contact_ui_os/src/main/ets/pages/ContactPages.ets', 'ContactPersonRow({ accountId: row.item.accountId', 'ContactPersonRow', page,
      { row: { item: { accountId: id } }, resolveContactOnline, osPersonSearch: () => ({ secondaryText: '' }) })
    const avatar = props('contact_ui_os/src/main/ets/view/ContactWidgets.ets', 'OsAvatar({ accountId: this.accountId', 'OsAvatar', list)
    const friendProfile = props('contact_ui_os/src/main/ets/pages/ContactProfilePage.ets', 'OsAvatar({ accountId: this.accountId', 'OsAvatar',
      { ...page, isFriend: true }, { resolveContactOnline })
    const strangerProfile = props('contact_ui_os/src/main/ets/pages/ContactProfilePage.ets', 'OsAvatar({ accountId: this.accountId', 'OsAvatar',
      { ...page, isFriend: false }, { resolveContactOnline })
    assert.deepEqual(dot(avatar), expected ? [expected] : [])
    assert.deepEqual(dot(friendProfile), expected ? [expected] : [])
    assert.deepEqual(dot(strangerProfile), [])
  }
})
function samplePage() {
  const source = read('imkit_sample_os/src/main/ets/pages/Index.ets')
  const getters = source.slice(source.indexOf('  @Computed get onlineConversationIds'), source.indexOf('  private observeConversationPresence')).replaceAll('@Computed ', '')
  const { Page } = compile(`export class Page { contacts; conversations; ${getters} }`, {
    resolveContactOnline, V2NIMConversationType: enums, ChatCore: { sdk: { conversationIdUtil: { parseConversationTargetId: id => id.split(':')[1] } } }
  })
  const page = new Page()
  page.contacts = { userStatuses: statuses, friends: [], users: [], teams: [] }
  page.conversations = { items: ['online', 'offline', 'unknown'].map(id => ({ conversation: { conversationId: 'p:' + id, type: 1 } })) }
  page.conversations.items.push({ conversation: { conversationId: 'g:offline', type: 2 } })
  return page
}
function conversationAvatar(page) {
  const source = read('conversation_ui_os/src/main/ets/view/ConversationRow.ets')
  const start = source.indexOf('      if (this.model.conversation.type'), end = source.indexOf('      this.unreadMarker()', start)
  const captured = []
  const { render } = compile(`export function render(){ ${source.slice(start, end)} }`, {
    V2NIMConversationType: enums, OsAvatar: value => captured.push(['person', value]), OsTeamAvatar: value => captured.push(['team', value])
  })
  render.call(page)
  return captured
}
test('the Sample, list and row builders carry all three presence states end to end and never give groups a person marker', () => {
  const page = samplePage()
  assert.deepEqual(Array.from(page.onlineConversationIds), ['p:online'])
  assert.deepEqual(Array.from(page.offlineConversationIds ?? []), ['p:offline'])
  Object.assign(page, { tabBarHidden: false, conversationSearchOpen: false })
  const listProps = props('imkit_sample_os/src/main/ets/pages/Index.ets', 'ConversationListPage({ conversations:', 'ConversationListPage', page, { OsMetrics: { contentBottom: 80 } })
  for (const [id, expected] of [['online', ['app.color.os_online']], ['offline', ['app.color.os_offline']], ['unknown', []]]) {
    const model = page.conversations.items.find(item => item.conversation.conversationId === 'p:' + id)
    const row = props('conversation_ui_os/src/main/ets/view/ConversationListPage.ets', 'ConversationRow({ model:', 'ConversationRow', { ...listProps, mentions: { ids: [] } }, { model })
    const captured = conversationAvatar({ ...row, mentions: { ids: [] }, ui: { direction: 0 } })
    assert.equal(captured[0][0], 'person')
    assert.deepEqual(dot(captured[0][1]), expected)
  }
  for (const type of [2, 3]) {
    const captured = conversationAvatar({ model: { conversation: { conversationId: 'g:offline', type } }, online: true, offline: true, mentions: { ids: [] }, ui: { direction: 0 } })
    assert.equal(captured.length, 1); assert.equal(captured[0][0], 'team')
    assert.equal(captured[0][1].offline, undefined)
  }
})
test('offline colors are module resources in both light and dark modes', () => {
  for (const mode of ['base', 'dark']) {
    const resources = JSON.parse(read(`chat_core_os/src/main/resources/${mode}/element/color.json`)).color
    const color = resources.find(item => item.name === 'os_offline')
    assert.ok(color, mode)
    assert.match(color.value, /^#[0-9a-f]{6}$/i)
    if (mode === 'base') assert.equal(color.value, '#D4D9DA')
  }
})
