const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { deferred, settle } = require('./state-harness.cjs')

function harness() {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
  const start = source.indexOf('  private async pickGroupAvatar(')
  assert.ok(start >= 0, 'group avatar sheet needs an upload/save entry')
  const method = source.slice(start, source.indexOf('  private hidePage(): void', start))
  const calls = [], picker = deferred(), selection = deferred(), permission = { editable: true }
  const context = {
    exports: {}, calls,
    cameraPicker: { PickerMediaType: { PHOTO: 'photo' }, pick: async () => picker.promise },
    camera: { CameraPosition: { CAMERA_POSITION_BACK: 1 } },
    pickTeamAvatarPhoto: async () => selection.promise,
    uploadTeamAvatarUri: async (uri, cacheDir, accountId) => {
      calls.push(['upload', uri, cacheDir, accountId])
      return 'https://new-avatar'
    },
    $r: value => value
  }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    activePage = true; teamId = 'g'; avatarBusy = false; avatarPickerOpen = false;
    state = { manages: () => permission.editable, currentAccountId: 'self', onUpdateTeam: async (id, params) => { calls.push(['update', id, params]); return true } };
    getUIContext = () => ({ getHostContext: () => ({ cacheDir: '/cache' }),
      getPromptAction: () => ({ showToast: options => calls.push(['toast', options]) }) });
    ${method}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, { ...context, calls, permission })
  const page = new context.exports.Page()
  return { page, calls, picker, selection, setEdits: value => permission.editable = value }
}

test('clicking Album on the group avatar sheet uploads the photo and saves the group avatar', async () => {
  const h = harness(), job = h.page.pickGroupAvatar(false)
  h.selection.resolve('photo://picked'); await job
  assert.deepEqual(h.calls.find(call => call[0] === 'upload'), ['upload', 'photo://picked', '/cache', 'self'])
  const update = h.calls.find(call => call[0] === 'update')
  assert.equal(update.length, 3)
  assert.equal(update[1], 'g')
  assert.equal(update[2].avatar, 'https://new-avatar')
  assert.equal(h.page.avatarBusy, false)
  assert.equal(h.page.avatarPickerOpen, false)
})

test('clicking Take Photo uses the native camera picker with the back camera', async () => {
  const h = harness(), job = h.page.pickGroupAvatar(true)
  await settle()
  assert.deepEqual(h.calls, [], 'camera picker is still open')
  h.picker.resolve({ resultCode: 0, resultUri: 'photo://shot' }); await job
  assert.deepEqual(h.calls.find(call => call[0] === 'upload'), ['upload', 'photo://shot', '/cache', 'self'])
  assert.equal(h.calls.some(call => call[0] === 'update'), true)
})

test('a group the current account cannot edit never opens a picker or updates the avatar', async () => {
  const h = harness(); h.setEdits(false)
  await h.page.pickGroupAvatar(false)
  assert.deepEqual(h.calls, [])
})

test('leaving the page while the system picker is open cannot upload or update the avatar', async () => {
  const h = harness(), job = h.page.pickGroupAvatar(false)
  h.page.activePage = false
  h.selection.resolve('photo://picked'); await job
  assert.equal(h.calls.some(call => call[0] === 'upload'), false)
  assert.equal(h.calls.some(call => call[0] === 'update'), false)
  assert.equal(h.page.avatarPickerOpen, false)
})

test('group avatar sheet follows the Take Photo / Album design and is wired to the group page avatar', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
  assert.match(source, /avatarEditable: this\.state\.manages\(this\.teamId\)/)
  assert.match(source, /if \(this\.state\.manages\(this\.teamId\)\) \{ this\.showAvatarSheet = true \}/)
  assert.match(source, /if \(!teamId \|\| !this\.state\.manages\(teamId\)\) \{ return \}/)
  assert.match(source, /os_team_shoot[^]*?os_camera/)
  assert.match(source, /os_team_album[^]*?os_team_album/)
  assert.match(source, /bindSheet\(this\.showAvatarSheet \|\| this\.removeSheetOpen(?: \|\| !!this\.permissionSheetField)?, this\.sheetContent/)
  assert.match(source, /@Builder private sheetContent\(\)[^]*?if \(this\.removeSheetOpen\) \{ this\.removeMemberSheet\(\) \}[^]*?else if \(this\.permissionSheetField\) \{ this\.permissionSheet\(\) \}[^]*?else \{ this\.avatarSheet\(\) \}/)
  assert.match(source, /if \(this\.removeSheetOpen \|\| this\.permissionSheetField \|\| this\.showAvatarSheet \|\| this\.showAvatar/)
  const widgets = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamWidgets.ets'), 'utf8')
  assert.match(widgets, /@Param avatarEditable: boolean = false/)
  assert.match(widgets, /if \(this\.avatarEditable\)[^]*?os_camera/)
  assert.match(widgets, /backgroundColor\(\$r\('app\.color\.os_control'\)\)/)
  const strings = JSON.parse(fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/resources/base/element/string.json'), 'utf8')).string
  assert.equal(strings.find(item => item.name === 'os_team_shoot').value, 'Take Photo')
  const zh = JSON.parse(fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/resources/zh_CN/element/string.json'), 'utf8')).string
  assert.equal(zh.find(item => item.name === 'os_team_shoot').value, '拍照')
})
