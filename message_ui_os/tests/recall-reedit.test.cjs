const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

test('own recalled message shows You recalled a message with a blue clickable Re-edit action', () => {
  const row = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MessageRow.ets'), 'utf8')
  assert.match(row, /this\.outgoing\(\) \? \$r\('app\.string\.os_msg_you_recalled'\) : \$r\('app\.string\.os_msg_recalled'\)/)
  assert.match(row, /if \(this\.outgoing\(\) && this\.model\.originalText\)[\s\S]*?Button\(\$r\('app\.string\.os_msg_reedit'\)\)\.fontSize\(12\)\.fontColor\(\$r\('app\.color\.os_link'\)\)[\s\S]*?onClick\(\(\) => this\.onReedit\(this\.model\)\)/)
  const strings = JSON.parse(fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/resources/base/element/string.json'), 'utf8')).string
  assert.equal(strings.find(item => item.name === 'os_msg_you_recalled')?.value, 'You recalled a message')
  assert.equal(strings.find(item => item.name === 'os_msg_reedit')?.value, 'Re-edit')
})
