const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.join(__dirname, '../src/main/ets')
class ChatRouteParams { constructor(conversationId, messageClientId = '') { this.conversationId = conversationId; this.messageClientId = messageClientId } }

function chatPage() {
  const source = fs.readFileSync(path.join(root, 'pages/ChatPage.ets'), 'utf8')
  const begin = source.indexOf('  private openInfo()')
  const end = source.indexOf('  private openGroupSettings()', begin)
  const context = { exports: {}, RouteNames: { CONTACT_INFO: 'OsContactInfo', GROUP_PROFILE: 'OsGroupProfile' },
    ChatCore: { sdk: { conversationIdUtil: { parseConversationTargetId: () => 'peer' } } },
    MessageContactParams: class { constructor() { this.accountId = ''; this.teamId = ''; this.conversationId = '' } } }
  vm.runInNewContext(ts.transpileModule(`class Page {${source.slice(begin, end)}}; exports.Page = Page`,
    { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  const page = new context.exports.Page(), entries = []
  const stack = { getAllPathName: () => entries.map(entry => entry.name), getParamByIndex: index => entries[index].param,
    pushPathByName: (name, param) => entries.push({ name, param }), removeByIndexes: indices => { for (const index of indices.sort((a, b) => b - a)) entries.splice(index, 1) },
    moveIndexToTop: index => { const [entry] = entries.splice(index, 1); entries.push(entry) } }
  Object.assign(page, { session: { isGroup: true, conversationId: 'group:team' }, state: { accountId: 'self' }, stack,
    dismissInput: () => {} })
  return { page, entries }
}

test('group chat sender avatar opens that sender contact profile', () => {
  const { page, entries } = chatPage()
  page.openSenderProfile({ message: { senderId: 'peer' } })
  assert.equal(entries.length, 1)
  assert.equal(entries[0].name, 'OsContactInfo')
  assert.equal(entries[0].param.accountId, 'peer')
  assert.equal(entries[0].param.teamId, '')
  assert.equal(entries[0].param.conversationId, 'group:team')
})

test('group chat ignores self avatar and non-group avatar profile navigation', () => {
  for (const [group, sender] of [[true, 'self'], [false, 'peer']]) {
    const { page, entries } = chatPage(); page.session.isGroup = group
    page.openSenderProfile({ message: { senderId: sender } })
    assert.equal(entries.length, 0)
  }
})

test('message row avatar click is wired only for non-selecting group rows', () => {
  const row = fs.readFileSync(path.join(root, 'view/MessageRow.ets'), 'utf8')
  const chat = fs.readFileSync(path.join(root, 'pages/ChatPage.ets'), 'utf8')
  assert.match(row, /@Event onAvatar: \(model: MessageModel\) => void/)
  assert.match(row, /\.onClick\(\(\) => \{ if \(!this\.selecting\) \{ this\.onAvatar\(this\.model\) \} \}\)/)
  assert.match(chat, /onAvatar: \(item: MessageModel\) => this\.openSenderProfile\(item\)/)
})
