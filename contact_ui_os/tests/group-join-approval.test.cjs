const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

test('group settings adds Join needs approval mapped like nimkit joinMode toggle', () => {
  const page = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
  const toggle = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamRuleSwitch.ets'), 'utf8')
  assert.match(page, /TeamRuleSwitch\(\{ title: \$r\('app\.string\.os_join_needs_approval'\), teamId: this\.teamId, field: 'joinMode'/)
  assert.match(page, /selectRule\('joinMode', value \? V2NIMTeamJoinMode\.V2NIM_TEAM_JOIN_MODE_APPLY : V2NIMTeamJoinMode\.V2NIM_TEAM_JOIN_MODE_FREE/)
  assert.match(toggle, /if \(this\.field === 'joinMode'\)[\s\S]*?V2NIM_TEAM_JOIN_MODE_FREE\) !==\s*V2NIMTeamJoinMode\.V2NIM_TEAM_JOIN_MODE_FREE/)
  const expected = { base: 'Join needs approval', zh_CN: '入群需要审核', ar: 'الانضمام يتطلب موافقة' }
  for (const [language, value] of Object.entries(expected)) {
    const strings = JSON.parse(fs.readFileSync(path.join(__dirname, `../../chat_core_os/src/main/resources/${language}/element/string.json`), 'utf8')).string
    assert.equal(strings.find(item => item.name === 'os_join_needs_approval')?.value, value, language)
  }
})
