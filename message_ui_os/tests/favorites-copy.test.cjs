const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

test('settings entry and Favorites page use Favorites instead of Saved Items', () => {
  const settings = fs.readFileSync(path.join(__dirname, '../../imkit_sample_os/src/main/ets/pages/SettingsPages.ets'), 'utf8')
  const page = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/SavedItemsPage.ets'), 'utf8')
  assert.match(settings, /SettingsLink\(\{ title: \$r\('app\.string\.os_saved_items'\)/)
  assert.match(page, /MessagePageHeader\(\{ title: \$r\('app\.string\.os_msg_saved_items'\)/)
  const expected = {
    base: { os_saved_items: 'Favorites', os_msg_saved_items: 'Favorites', os_msg_remove_saved: 'Remove from Favorites?', os_msg_remove_saved_body: 'This message will be removed from Favorites.' },
    zh_CN: { os_saved_items: '我的收藏', os_msg_saved_items: '收藏', os_msg_remove_saved: '移除收藏消息？', os_msg_remove_saved_body: '此消息将从收藏中移除。' },
    ar: { os_saved_items: 'المفضلة', os_msg_saved_items: 'المفضلة', os_msg_remove_saved: 'إزالة الرسالة من المفضلة؟', os_msg_remove_saved_body: 'ستُزال هذه الرسالة من المفضلة.' }
  }
  for (const [language, values] of Object.entries(expected)) {
    const strings = JSON.parse(fs.readFileSync(path.join(__dirname, `../../chat_core_os/src/main/resources/${language}/element/string.json`), 'utf8')).string
    for (const [key, value] of Object.entries(values)) {
      assert.equal(strings.find(item => item.name === key)?.value, value, `${language}:${key}`)
    }
  }
})
