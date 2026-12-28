const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

test('marked messages page title is Mark', () => {
  const page = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessagePinsPage.ets'), 'utf8')
  assert.match(page, /MessagePinsPage[\s\S]*?Text\(\$r\('app\.string\.os_msg_pinned_title'\)\)/)
  const expected = { base: 'Mark', zh_CN: '标记', ar: 'العلامة' }
  for (const [language, title] of Object.entries(expected)) {
    const strings = JSON.parse(fs.readFileSync(path.join(__dirname, `../../chat_core_os/src/main/resources/${language}/element/string.json`), 'utf8')).string
    assert.equal(strings.find(item => item.name === 'os_msg_pinned_title')?.value, title, language)
    assert.equal(strings.find(item => item.name === 'os_msg_pinned_messages')?.value, title, language)
    assert.equal(strings.find(item => item.name === 'os_profile_pinned_messages')?.value, title, language)
  }
})

test('Mark list hides the header more menu and keeps only Unmark in the per-message menu', () => {
  const page = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessagePinsPage.ets'), 'utf8')
  const header = page.slice(page.indexOf('  @Builder private pageHeader()'), page.indexOf('  build()'))
  assert.doesNotMatch(header, /os_chat_more|bindMenu|pageMenu/)
  assert.match(page, /this\.moreButton\(pin\)/)
  assert.match(page, /OsIcon\(\{ source: \$r\('app\.media\.os_chat_more'\)/)
  assert.doesNotMatch(page, /os_msg_view_in_chat/)
  assert.match(page, /MenuItem\(\{ startIcon: \$r\('app\.media\.os_menu_mark'\), content: \$r\('app\.string\.os_msg_unpin'\) \}\)/)
  assert.match(page, /this\.menuPinId = ''\s*this\.unpin\(pin\)/)
  const state = fs.readFileSync(path.join(__dirname, '../src/main/ets/state/MessagePins.ets'), 'utf8')
  assert.match(state, /\(b\.createTime \?\? 0\) - \(a\.createTime \?\? 0\)/)
})

test('marked-by label shows the operator name before Marked', () => {
  const strings = JSON.parse(fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/resources/base/element/string.json'), 'utf8')).string
  assert.equal(strings.find(item => item.name === 'os_msg_pinned_by')?.value, '%s Marked')
  const label = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MessagePinLabel.ets'), 'utf8')
  assert.match(label, /Text\(\$r\('app\.string\.os_msg_pinned_by', this\.operatorName\)\)/)
})

test('Mark list keeps text summaries and reuses the chat message body for non-text messages', () => {
  const page = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessagePinsPage.ets'), 'utf8')
  const preview = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MessagePinPreview.ets'), 'utf8')
  assert.match(page, /MessagePinPreview\(\{ model: this\.pins\.modelFor\(pin\)/)
  assert.match(preview, /if \(this\.model && this\.model\.message\.messageType !== 0\)/)
  assert.match(preview, /MessageBody\(\{ model: this\.model, maxWidth: this\.maxWidth, bubbleStyle: false, forceIncoming: true/)
  assert.match(preview, /Text\(messagePinPreview\(this\.model\)\)/)
})
