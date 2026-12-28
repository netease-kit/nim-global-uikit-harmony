const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')
const page = read('contact_ui_os/src/main/ets/pages/ContactPages.ets')

test('blocked friends are removed from the contacts friend list and refresh when block state changes', () => {
  const contacts = page.slice(page.indexOf('export struct ContactsPage'), page.indexOf('struct ContactUtilityPage'))
  assert.match(contacts, /@Monitor\('state\.friends', 'state\.users', 'state\.blockedAccountIds', 'query', 'ui\.language'\)/)
  assert.match(contacts, /if \(\(this\.state\.blockedAccountIds \?\? \[\]\)\.includes\(friend\.accountId\)\) \{ return false \}/)
  const filter = contacts.slice(contacts.indexOf('this.state.friends.filter'), contacts.indexOf('const snapshot'))
  assert.ok(filter.includes('blockedAccountIds ?? []).includes(friend.accountId)'))
})

test('block selection title includes the selected count and selected area appears after checking', () => {
  const methods = page.slice(page.indexOf('  private title(): Resource'), page.indexOf('  private fieldTitle'))
  const context = { exports: {}, $r: (key, ...args) => ({ key, args }) }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    kind = 'block_select'; field = ''; blockSelected = ['a', 'b']; state = {}; ${methods}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const title = new context.exports.Page().title()
  assert.equal(title.key, 'app.string.os_select_contacts_count')
  assert.deepEqual(Array.from(title.args), ['2'])
  const area = page.slice(page.indexOf('  @Builder private blockSelectedArea()'), page.indexOf('  @Builder private blockSelector()'))
  assert.match(area, /if \(this\.kind === 'block_select' && this\.blockSelected\.length > 0\)/)
  assert.match(area, /ForEach\(this\.blockSelected/)
  assert.match(area, /toggleBlocked\(id\)/)
  assert.match(page, /this\.blockSelectedArea\(\); this\.blockSelector\(\)/)
  for (const [language, value] of [['base', 'Select Contacts (%s)'], ['zh_CN', '选择联系人（%s）'], ['ar', 'اختيار جهات الاتصال (%s)']]) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    assert.equal(strings.find(item => item.name === 'os_select_contacts_count')?.value, value, language)
  }
})

test('verification tabs and group verification copy exist in all three languages', () => {
  const expected = {
    base: { friend: 'Friends', group: 'Groups', empty: 'No group verification messages' },
    zh_CN: { friend: '好友', group: '群组', empty: '暂无入群验证消息' },
    ar: { friend: 'الأصدقاء', group: 'المجموعات', empty: 'لا توجد رسائل تحقق للمجموعات' }
  }
  for (const [language, labels] of Object.entries(expected)) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    const value = name => strings.find(item => item.name === name)?.value
    assert.equal(value('os_verify_tab_friend'), labels.friend, language + ' friend tab')
    assert.equal(value('os_verify_tab_group'), labels.group, language + ' group tab')
    assert.equal(value('os_team_verify_empty'), labels.empty, language + ' empty state')
  }
})
