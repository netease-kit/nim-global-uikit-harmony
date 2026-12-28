const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const read = file => fs.readFileSync(path.join(__dirname, '../..', file), 'utf8')

test('read status page lists Unread before Read and omits message preview and member navigation', () => {
  const page = read('message_ui_os/src/main/ets/pages/ReadReceiptsPage.ets')
  assert.match(page, /@Local readTab: boolean = false/, 'Unread is selected first')
  assert.match(page, /this\.tab\(false\); this\.tab\(true\)/, 'Unread tab appears before Read')
  assert.doesNotMatch(page, /MessageBody|messageSceneTitle|caption:/, 'no message preview or conversation name')
  assert.doesNotMatch(page, /RouteNames\.CONTACT_INFO|os_chevron_end|MessageContactParams/, 'member rows are not clickable')
  assert.match(page, /MessagePageHeader\(\{ title: \$r\('app\.string\.os_msg_read_receipts'\), material: false, onBack/)
  assert.doesNotMatch(page, /os_surface/, 'tabs and rows use the plain page background instead of gray cards')
  assert.match(page, /\.height\(2\)/, 'selected tab uses an underline')
})

test('read status title is localized as Read Status', () => {
  const expected = { base: 'Read Status', zh_CN: '阅读状态', ar: 'حالة القراءة' }
  for (const [language, title] of Object.entries(expected)) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    assert.equal(strings.find(item => item.name === 'os_msg_read_receipts')?.value, title, language)
  }
})
