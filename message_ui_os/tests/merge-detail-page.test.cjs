const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')
const root = path.resolve(__dirname, '..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('merge detail forces every message onto the incoming start side and removes the duplicate Chat history row', () => {
  const page = read('src/main/ets/pages/MergeDetailPage.ets')
  assert.match(page, /MessageRow\(\{[^]*?forceIncoming: true/, 'all messages, including own messages, use the incoming start bubble style')
  assert.match(page, /MessagePageHeader\(\{ title: this\.model\?\.merge\?\.sessionName \|\| \$r\('app\.string\.os_msg_chat_history'\)/)
  assert.doesNotMatch(page, /os_msg_chat_history[\s\S]*?Text\(this\.model\.mergeMessages\.length/, 'no second Chat history row in the list')
  assert.doesNotMatch(page, /os_forward/, 'the redundant forward icon row is removed')
})

test('merge message card uses the orange line and four summaries without the Chat history footer', () => {
  const body = read('src/main/ets/view/MessageBody.ets')
  const begin = body.indexOf('  private mergeCard()')
  const end = body.indexOf('  @Builder\n  private callCard()', begin)
  const card = body.slice(begin, end)
  assert.match(card, /os_msg_merge_line/)
  assert.match(card, /abstracts\?\.slice\(0, 4\)/)
  assert.doesNotMatch(card, /Text\(\$r\('app\.string\.os_msg_chat_history'\)\)/, 'the footer is replaced by the plain summary card')
  assert.doesNotMatch(card, /os_chevron_end/)
  assert.match(read('src/main/ets/custom/MergeProtocol.ets'), /index < 4/)
  const colors = JSON.parse(read('../chat_core_os/src/main/resources/base/element/color.json')).color
  assert.ok(colors.some(item => item.name === 'os_msg_merge_line' && item.value === '#FF9500'))
})

