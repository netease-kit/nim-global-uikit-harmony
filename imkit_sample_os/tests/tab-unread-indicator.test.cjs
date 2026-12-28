const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('Contacts tab shows the same red dot when friend or group verification messages are unread', () => {
  const label = read('imkit_sample_os/src/main/ets/view/MainTabLabel.ets')
  assert.match(label, /import \{ ContactState \} from '@nimkit-overseas\/contact_ui_os'/)
  assert.match(label, /@Local contacts: ContactState = ContactState\.shared/)
  assert.match(label, /\(this\.params\.index === 0 && this\.conversations\.unreadCount > 0\) \|\|/)
  assert.match(label, /\(this\.params\.index === 1 && this\.contacts\.applicationUnreadCount > 0\)/)
  assert.ok(!label.includes('friendApplicationUnreadCount'), 'group verification unread must also light the tab dot')
  assert.match(label, /Blank\(\)\.width\(8\.5\)\.height\(8\.5\)\.borderRadius\(5\)\.backgroundColor\(\$r\('app\.color\.os_danger'\)\)/)
})
