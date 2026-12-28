const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

test('group mute switch is visible to the group owner only, matching nimkit', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
  const start = source.indexOf("TeamSection({ title: $r('app.string.os_team_my_settings') })")
  const block = source.slice(start, source.indexOf("TeamSection({ title: $r('app.string.os_team_permission') })", start))
  assert.match(block, /if \(this\.state\.owner\(this\.teamId\)\) \{\s*TeamRuleSwitch\(\{ title: \$r\('app\.string\.os_mute_group'\)/)
  assert.doesNotMatch(block, /if \(this\.state\.manages\(this\.teamId\)\) \{\s*TeamRuleSwitch\(\{ title: \$r\('app\.string\.os_mute_group'\)/)
})
