const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

function read(file) { return fs.readFileSync(path.join(__dirname, '../src/main/ets', file), 'utf8') }

test('copy, forward, and favorite success each show the expected toast', () => {
  const chat = read('pages/ChatPage.ets')
  const actions = read('view/MessageActions.ets')
  const forward = read('pages/ForwardSelectPage.ets')
  assert.match(chat, /setData[\s\S]*?\.then\(\(\) => \{[\s\S]*?this\.session\.closeMenu\(\)[\s\S]*?showToast\(\{ message: \$r\('app\.string\.os_copied'\) \}\)/)
  assert.match(actions, /saveMessages\(this\.session, \[this\.model\]\)\.then\(\(saved: boolean\) => \{[\s\S]*?if \(saved\) \{[\s\S]*?os_msg_favorited/)
  assert.match(forward, /completed\.size === selected\.length\) \{[\s\S]*?os_msg_forwarded[\s\S]*?this\.stack\.pop\(\)/)
})

test('copy, forwarded, and favorited toast resources exist in all languages', () => {
  const expected = {
    base: { os_copied: 'Copied', os_msg_forwarded: 'Forwarded', os_msg_favorited: 'Favorited' },
    zh_CN: { os_copied: '已复制', os_msg_forwarded: '已转发', os_msg_favorited: '已收藏' },
    ar: { os_copied: 'تم النسخ', os_msg_forwarded: 'تمت إعادة التوجيه', os_msg_favorited: 'تمت الإضافة إلى المفضلة' }
  }
  for (const [language, values] of Object.entries(expected)) {
    const strings = JSON.parse(fs.readFileSync(path.join(__dirname, `../../chat_core_os/src/main/resources/${language}/element/string.json`), 'utf8')).string
    for (const [key, value] of Object.entries(values)) {
      assert.equal(strings.find(item => item.name === key)?.value, value, `${language}:${key}`)
    }
  }
})
