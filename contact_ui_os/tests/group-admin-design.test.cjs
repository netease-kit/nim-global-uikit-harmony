const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('Permission section exposes Administrator to the owner and navigates to the administrator page', () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  const info = page.slice(page.indexOf('  @Builder private groupInfo()'), page.indexOf('  @Builder private menuHeader('))
  assert.match(info, /if \(this\.state\.owner\(this\.teamId\)\) \{\s*TeamSetting\(\{ title: \$r\('app\.string\.os_manager'\), onPress: \(\) => this\.open\(RouteNames\.GROUP_MANAGERS\) \}\)/)
  assert.match(page, /if \(this\.kind === 'managers'\) \{ return this\.mode === 'select' \? \$r\('app\.string\.os_select'\) : \$r\('app\.string\.os_manager'\) \}/)
})

test('Administrator page lists Owner and admins with Remove, plus an Add Administrator row', () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  const admin = page.slice(page.indexOf('  @Builder private administratorRow('), page.indexOf('  @Builder private addAdministratorRow('))
  assert.ok(admin.length > 0)
  assert.match(admin, /os_group_owner_role/)
  assert.match(admin, /Button\(\$r\('app\.string\.os_remove'\)\)[^]*?this\.openRemoveAdmin\(member\)/)
  assert.match(admin, /fontSize\(14\)\.fontWeight\(FontWeight\.Regular\)/)
  assert.match(admin, /\.margin\(\{ end: LengthMetrics\.vp\(14\) \}\)/)
  const add = page.slice(page.indexOf('  @Builder private addAdministratorRow('), page.indexOf('  @Builder private pageList()'))
  assert.match(add, /os_add_administrator/)
  assert.match(add, /this\.open\(RouteNames\.GROUP_MANAGERS, '', 'select'\)/)
  assert.match(page, /this\.kind === 'managers' && this\.mode === 'select'/)
  assert.match(page, /ForEach\(this\.adminRows\(\), \(row: ContactSectionRow<V2NIMTeamMember>\)[^]*?TeamChoiceRow\(\{ accountId: row\.item\.accountId/)
})

test('selecting new administrators uses checkboxes, letter sections, and grants manager role on Done', async () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  const methods = page.slice(page.indexOf('  private async save(): Promise<void>'), page.indexOf('  private canSave(): boolean'))
  const calls = []
  const context = { exports: {}, calls, state: {
    owner: () => true, busy: false,
    onSetManager: async (teamId, accountId, manager) => { calls.push([teamId, accountId, manager]); return true }
  } }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    kind = 'managers'; mode = 'select'; teamId = 'g'; selected = ['aisha', 'bella']; activePage = true;
    pathStack = { pop: () => calls.push(['pop']) }; state; ${methods}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const p = new context.exports.Page()
  p.state = context.state
  await p.save()
  const grants = calls.filter(call => call.length === 3)
  assert.equal(grants.length, 2)
  assert.deepEqual(grants.map(call => call[0]), ['g', 'g'])
  assert.deepEqual(grants.map(call => call[1]), ['aisha', 'bella'])
  assert.deepEqual(grants.map(call => call[2]), [true, true])
  assert.equal(calls.length, 3)
  assert.equal(calls[2][0], 'pop')
})

test('removing an administrator opens the admin confirmation sheet and clears manager role after success', async () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  const methods = page.slice(page.indexOf('  private openRemoveAdmin('), page.indexOf('  private hidePage(): void'))
  const calls = []
  const context = { exports: {}, calls, role: { manager: 2 },
    V2NIMTeamMemberRole: { V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2 } }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    kind = 'managers'; teamId = 'g'; activePage = true; removeSheetOpen = false; removeName = ''; removeTeamId = '';
    removeAccountId = ''; removeKind = 'member'; state = { busy: false, owner: () => true,
      name: () => 'Aisha Patel', onSetManager: async (teamId, accountId, manager) => { calls.push([teamId, accountId, manager]); return true } };
    ${methods}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const p = new context.exports.Page()
  p.openRemoveAdmin({ accountId: 'aisha', memberRole: 2 })
  assert.equal(p.removeSheetOpen, true)
  assert.equal(p.removeKind, 'admin')
  await p.confirmRemoveAdmin()
  assert.equal(calls.length, 1)
  assert.deepEqual(Array.from(calls[0]), ['g', 'aisha', false])
  assert.equal(p.removeSheetOpen, false)
  assert.equal(p.removeKind, 'member')
})

test('Select includes every non-owner member and shows existing admins as light locked checks', () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  const methods = page.slice(page.indexOf('  private adminCandidates('), page.indexOf('  private adminRows('))
  const context = { exports: {},
    V2NIMTeamMemberRole: { V2NIM_TEAM_MEMBER_ROLE_OWNER: 1, V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2, V2NIM_TEAM_MEMBER_ROLE_NORMAL: 0 },
    compareTeamMembers: (left, right) => right.memberRole === 2 ? 1 : left.memberRole === 2 ? -1 : 0 }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    teamId = 'g'; state = { members: [
      { teamId: 'g', accountId: 'owner', inTeam: true, memberRole: 1 },
      { teamId: 'g', accountId: 'admin', inTeam: true, memberRole: 2 },
      { teamId: 'g', accountId: 'normal', inTeam: true, memberRole: 0 },
      { teamId: 'g', accountId: 'gone', inTeam: false, memberRole: 0 }
    ] };
    personSearch() { return { matches: true } }
    ${methods}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const ids = new context.exports.Page().adminCandidates().map(member => member.accountId)
  assert.ok(ids.includes('admin') && ids.includes('normal'), 'existing admins remain visible in Select')
  assert.ok(!ids.includes('owner') && !ids.includes('gone'))
  assert.match(page, /selected: row\.item\.memberRole === V2NIMTeamMemberRole\.V2NIM_TEAM_MEMBER_ROLE_MANAGER \|\|\s*this\.selected\.includes\(row\.item\.accountId\)/)
  assert.match(page, /locked: row\.item\.memberRole === V2NIMTeamMemberRole\.V2NIM_TEAM_MEMBER_ROLE_MANAGER/)
  const widgets = read('contact_ui_os/src/main/ets/view/TeamWidgets.ets')
  assert.match(widgets, /@Param locked: boolean = false/)
  assert.match(widgets, /os_selection_disabled/)
  assert.match(widgets, /if \(!this\.locked\) \{ this\.onPress\(\) \}/)
  for (const mode of ['base', 'dark']) {
    const colors = JSON.parse(read(`chat_core_os/src/main/resources/${mode}/element/color.json`)).color
    assert.equal(colors.find(item => item.name === 'os_selection_disabled')?.value, '#A6D0FF', mode)
  }
})

test('administrator copy exists in all three languages', () => {
  const expected = {
    base: ['Add Administrator', "Remove %s's admin privileges?"],
    zh_CN: ['添加管理员', '移除 %s 的管理员权限？'],
    ar: ['إضافة مشرف', 'إزالة صلاحيات الإشراف عن %s؟']
  }
  for (const [language, [add, title]] of Object.entries(expected)) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    const value = key => strings.find(item => item.name === key)?.value
    assert.equal(value('os_add_administrator'), add, language)
    assert.equal(value('os_remove_admin_confirm_title'), title, language)
    assert.equal(value('os_manager'), language === 'base' ? 'Administrator' : language === 'zh_CN' ? '管理员' : 'مشرف', language)
  }
})
