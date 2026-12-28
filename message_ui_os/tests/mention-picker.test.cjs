const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function fixture() {
  let source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MentionPicker.ets'), 'utf8')
  source = source.slice(source.indexOf('@ComponentV2'), source.indexOf('  @Builder private sectionTitle')) + '\n}'
  source = source.replace('@ComponentV2', '').replace('export struct MentionPicker', 'export class MentionPicker')
    .replace(/@(?:Param|Require|Local|Event)\s*/g, '').replace(/@Monitor\([^\n]*\)\s*/g, '')
    .replace('@Computed ', '')
  const { load } = require('./person-search-harness.cjs')
  const context = { exports: {}, MessageState: { shared: { accountId: 'self', friends: [] } }, OsUiState: { shared: {} }, $r: () => ({ id: 1 }),
    ...load('OsPersonSearch'), ChatCore: { sdk: { loginService: { getLoginUser: () => 'self' }, friendService: { getFriendByIds: async () => [] } } } }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const picker = new context.exports.MentionPicker(), inserted = [], events = []
  picker.session = { inputAllowed: true, isGroup: true, mentionStart: 0, mentionQuery: '', mentionUsers: [{ accountId: 'alice', name: 'Alice' }, { accountId: 'self' }],
    canMentionEveryone: false, insertMention: (...args) => { inserted.push(args); picker.session.mentionStart = -1 } }
  picker.getUIContext = () => ({ getFocusController: () => ({ clearFocus: () => events.push('blur') }),
    getHostContext: () => ({ resourceManager: { getStringSync: () => 'All' } }) })
  picker.onSelected = () => events.push('editor')
  return { picker, inserted, events }
}
test('mention sheet opens for group input, cancel suppresses that token, a later mention opens again', () => {
  const { picker, inserted } = fixture()
  picker.syncVisibility(); assert.equal(picker.sheetOpen, true)
  picker.disappeared(); picker.syncVisibility(); assert.equal(picker.sheetOpen, false)
  picker.session.mentionStart = -1; picker.syncVisibility()
  picker.session.mentionStart = 0; picker.syncVisibility(); assert.equal(picker.sheetOpen, true)
  picker.session.inputAllowed = false; picker.syncVisibility(); assert.equal(picker.sheetOpen, false)
  assert.deepEqual(inserted, [])
})
test('member tap inserts immediately, closes the sheet and restores editing after dismissal', () => {
  const { picker, inserted, events } = fixture()
  picker.syncVisibility(); assert.equal(inserted.length, 0)
  picker.memberFilter = 'ali'; const users = picker.mentionUsers(); assert.equal(users.length, 1)
  assert.equal(users[0], picker.session.mentionUsers[0])
  picker.mention(users[0])
  assert.deepEqual(inserted, [['alice', 'Alice']]); assert.equal(picker.sheetOpen, false)
  assert.ok(!events.includes('editor'), 'editor resumes after the native sheet disappears')
  picker.disappeared(); assert.equal(events.at(-1), 'editor')
})
test('mention all inserts immediately only with permission, and stale or self member taps are ignored', () => {
  const { picker, inserted } = fixture()
  picker.syncVisibility(); picker.mentionEveryone(); assert.equal(inserted.length, 0)
  picker.session.canMentionEveryone = true; picker.mentionEveryone(); assert.deepEqual(inserted, [['', 'All', true]])
  assert.equal(picker.sheetOpen, false)
  const removed = fixture(); removed.picker.mention({ accountId: 'deleted' }); removed.picker.mention({ accountId: 'self' })
  assert.deepEqual(removed.inserted, [])
})
test('member tap respects the current input gate and existing mention token', () => {
  for (const unavailable of ['inputAllowed', 'mentionStart']) {
    const { picker, inserted } = fixture()
    picker.syncVisibility()
    if (unavailable === 'inputAllowed') { picker.session.inputAllowed = false } else { picker.session.mentionStart = -1 }
    picker.mention(picker.session.mentionUsers[0]); picker.mentionEveryone()
    assert.deepEqual(inserted, [])
  }
})

test('mention all copy uses All in every language', () => {
  const expected = { base: 'All', zh_CN: '所有人', ar: 'الجميع' }
  for (const [language, label] of Object.entries(expected)) {
    const strings = JSON.parse(fs.readFileSync(path.join(__dirname, `../../chat_core_os/src/main/resources/${language}/element/string.json`), 'utf8')).string
    assert.equal(strings.find(item => item.name === 'os_msg_mention_all')?.value, label, language)
  }
})
