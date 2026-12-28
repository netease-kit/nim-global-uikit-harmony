const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('Members page uses a person-add header button that opens the same invite route as group info +', () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  const header = page.slice(page.indexOf('  @Builder private menuHeader('), page.indexOf('  @Builder private menuAction('))
  assert.match(header, /if \(this\.kind === 'members'\)[^]*?if \(this\.state\.invites\(this\.teamId\)\)/)
  assert.match(header, /source: \$r\('app\.media\.os_contacts_add_header'\)[^]*?onPress: \(\) => this\.open\(RouteNames\.GROUP_MEMBERS, '', 'invite'\)/)
  assert.match(page, /onInvite: \(\) => this\.open\(RouteNames\.GROUP_MEMBERS, '', 'invite'\)/)
  assert.doesNotMatch(header.slice(header.indexOf("this.kind === 'members'"), header.indexOf('} else if')), /os_chat_more/)
})

test('member rows support swipe-to-remove with a red delete button and confirmation bottom sheet', () => {
  const widgets = read('contact_ui_os/src/main/ets/view/TeamWidgets.ets')
  const row = widgets.slice(widgets.indexOf('export struct TeamMemberRow'), widgets.indexOf('export struct TeamProfileIdentity'))
  assert.ok(row.length > 0)
  assert.match(row, /\.swipeAction\(\{ end: this\.swipeTray, onOffsetChange:/)
  assert.match(row, /os_conversation_swipe_delete/)
  assert.match(row, /backgroundColor\(\$r\('app\.color\.os_danger'\)\)/)
  assert.match(row, /@Param removable: boolean = false/)
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  assert.match(page, /removable: this\.state\.managesMember\(this\.teamId, member\.accountId\)/)
  assert.match(page, /os_remove_member_title/)
  assert.match(page, /bindSheet\(this\.showAvatarSheet \|\| this\.removeSheetOpen(?: \|\| !!this\.permissionSheetField)?, this\.sheetContent/)
  assert.match(page, /this\.state\.onRemoveMember\(teamId, accountId\)/)
  assert.match(page, /Button\(\$r\('app\.string\.os_remove'\)\)\.fontSize\(16\)\.fontColor\(\$r\('app\.color\.os_danger'\)\)/)
  assert.match(page, /Button\(\$r\('app\.string\.os_cancel'\)\)/)
})

test('remove confirmation requires permission and only closes after a successful kick', async () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  const methods = page.slice(page.indexOf('  private openRemoveMember('), page.indexOf('  private hidePage(): void'))
  assert.ok(methods.length > 0)
  const calls = []
  let permitted = true, saved = false
  const context = { exports: {}, calls, permission: { permitted }, result: { saved } }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    kind = 'members'; teamId = 'g'; activePage = true; removeSheetOpen = false; removeName = ''; removeTeamId = ''; removeAccountId = '';
    state = { busy: false, managesMember: () => permission.permitted, name: () => 'Aaron Nelson',
      onRemoveMember: async (teamId, accountId) => { calls.push(['remove', teamId, accountId]); return result.saved } };
    ${methods}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const p = new context.exports.Page()
  p.openRemoveMember({ accountId: 'aaron' })
  assert.equal(p.removeSheetOpen, true)
  assert.equal(p.removeName, 'Aaron Nelson')
  await p.confirmRemoveMember()
  assert.equal(calls.length, 1)
  assert.deepEqual(Array.from(calls[0]), ['remove', 'g', 'aaron'])
  assert.equal(p.removeSheetOpen, true, 'failed kick keeps the sheet open')
  context.result.saved = true
  await p.confirmRemoveMember()
  assert.equal(p.removeSheetOpen, false)
  assert.equal(p.removeName, '')
  context.permission.permitted = false
  p.openRemoveMember({ accountId: 'bella' })
  assert.equal(p.removeSheetOpen, false, 'members without permission cannot open the sheet')
})

test('remove title copy exists in all three languages', () => {
  const expected = { base: 'Remove %s', zh_CN: '移除 %s', ar: 'إزالة %s' }
  for (const [language, title] of Object.entries(expected)) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    assert.equal(strings.find(item => item.name === 'os_remove_member_title').value, title, language)
  }
})
