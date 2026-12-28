const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('conversation plus menu uses the four design labels and leaves the QR item out', () => {
  const page = read('conversation_ui_os/src/main/ets/view/ConversationListPage.ets')
  const menu = page.slice(page.indexOf('private newChatMenu()'), page.indexOf('private header()'))
  const lines = menu.split('\n').filter(line => line.includes('this.menuItem('))
  assert.equal(lines.length, 4)
  assert.match(lines[0], /os_add_friend/)
  assert.match(lines[1], /os_join_group/)
  assert.match(lines[2], /os_discussion_group/)
  assert.match(lines[3], /os_new_group/)
  for (const line of lines) {
    assert.ok(!line.includes('os_advanced_group'), 'menu must not show the search-section label Advanced Group')
    assert.ok(!line.includes('scan'), 'QR item is out of scope')
  }
})

test('menu label copy matches the design in all three languages', () => {
  const expected = {
    base: ['Add Friend', 'Join Group', 'New Discussion', 'New Group'],
    zh_CN: ['添加好友', '加入群聊', '发起讨论', '新建群聊'],
    ar: ['إضافة صديق', 'الانضمام إلى المجموعة', 'نقاش جديد', 'مجموعة جديدة']
  }
  const keys = ['os_add_friend', 'os_join_group', 'os_discussion_group', 'os_new_group']
  for (const [language, labels] of Object.entries(expected)) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    keys.forEach((key, index) => {
      assert.equal(strings.find(item => item.name === key)?.value, labels[index], `${language}:${key}`)
    })
  }
  assert.equal(JSON.parse(read('chat_core_os/src/main/resources/base/element/string.json')).string
    .find(item => item.name === 'os_advanced_group')?.value, 'Advanced Group')
})
