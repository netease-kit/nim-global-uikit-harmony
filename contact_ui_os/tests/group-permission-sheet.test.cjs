const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

test('Invite others and Edit group info open a titled bottom sheet instead of navigating', () => {
  const page = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
  assert.doesNotMatch(page, /open\(RouteNames\.GROUP_PERMISSIONS, 'invite'\)/)
  assert.doesNotMatch(page, /open\(RouteNames\.GROUP_PERMISSIONS, 'edit'\)/)
  assert.match(page, /onPress: \(\) => \{ this\.permissionSheetField = 'invite' \}/)
  assert.match(page, /onPress: \(\) => \{ this\.permissionSheetField = 'edit' \}/)
  assert.match(page, /\.bindSheet\(this\.showAvatarSheet \|\| this\.removeSheetOpen \|\| !!this\.permissionSheetField/)
  assert.match(page, /@Builder private permissionSheet\(\)[\s\S]*?Text\(this\.permissionSheetField === 'invite' \? \$r\('app\.string\.os_invite_permission'\) : \$r\('app\.string\.os_edit_permission'\)\)/)
  assert.match(page, /TeamRuleChoice\(\{ title: \$r\('app\.string\.os_admins_only'\), teamId: this\.teamId, field: 'inviteMode'/)
  assert.match(page, /TeamRuleChoice\(\{ title: \$r\('app\.string\.os_all_members'\), teamId: this\.teamId, field: 'updateInfoMode'/)
})
