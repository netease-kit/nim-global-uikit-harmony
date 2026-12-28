const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

test('group settings shows Group ID with a space under the group name', () => {
  const widgets = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamWidgets.ets'), 'utf8')
  const identity = widgets.slice(widgets.indexOf('export struct TeamProfileIdentity'), widgets.indexOf('export struct TeamIntro'))
  assert.match(identity, /Text\(\$r\('app\.string\.os_search_result_group_id', this\.teamId\)\)/)
  const expected = { base: 'Group ID: %s', zh_CN: '群 ID：%s', ar: 'معرّف المجموعة: %s' }
  for (const [language, value] of Object.entries(expected)) {
    const strings = JSON.parse(fs.readFileSync(path.join(__dirname, `../../chat_core_os/src/main/resources/${language}/element/string.json`), 'utf8')).string
    assert.equal(strings.find(item => item.name === 'os_search_result_group_id')?.value, value, language)
  }
})
