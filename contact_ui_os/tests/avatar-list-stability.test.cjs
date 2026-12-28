const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('team lists use stable per-row keys instead of the data source revision', () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  assert.ok(!page.includes('this.members.revision'))
  assert.ok(!page.includes('this.friends.revision'))
  assert.ok(!page.includes('this.groups.revision'))
  const refresh = page.slice(page.indexOf('  refreshLists(): void {'), page.indexOf('  private listsPage(): void {'))
  assert.match(refresh, /this\.friends\.replace\([^]*?row => this\.friendRowKey\(row\)\)/)
  assert.match(refresh, /this\.members\.replace\([^]*?member => this\.memberRowKey\(member\)\)/)
  assert.match(refresh, /this\.groups\.replace\(groups, team => this\.groupRowKey\(team\)\)/)
  assert.match(page, /LazyForEach\(this\.members,[^]*?=> this\.memberRowKey\(member\)\)/)
  assert.match(page, /LazyForEach\(this\.friends,[^]*?=> this\.friendRowKey\(row\)\)/)
  assert.match(page, /LazyForEach\(this\.groups,[^]*?=> this\.groupRowKey\(team\)\)/)
})

test('contact and create-team lists do not reload avatars when only unrelated state changes', () => {
  for (const file of ['contact_ui_os/src/main/ets/pages/ContactPages.ets', 'contact_ui_os/src/main/ets/pages/CreateTeamPage.ets']) {
    const page = read(file)
    assert.ok(!page.includes('this.friends.revision'), file)
    assert.match(page, /this\.friends\.replace\([^]*?row => this\.friendRowKey\(row\)\)/, file)
  }
})

test('contact data source skips listener reload when keyed visible rows are unchanged', () => {
  const source = read('contact_ui_os/src/main/ets/state/ContactDataSource.ets')
  const dataModule = { exports: {} }
  vm.runInNewContext(ts.transpileModule(source,
    { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText,
  { exports: dataModule.exports })
  const data = new dataModule.exports.ContactDataSource()
  let reloads = 0
  data.registerDataChangeListener({ onDataReloaded() { reloads++ } })
  data.replace([{ accountId: 'a', name: 'A' }, { accountId: 'b', name: 'B' }], item => item.accountId)
  assert.equal(reloads, 1)
  assert.equal(data.revision, 1)
  data.replace([{ accountId: 'a', name: 'A' }, { accountId: 'b', name: 'B' }], item => item.accountId)
  assert.equal(reloads, 1, 'same visible rows must not rebuild list items')
  assert.equal(data.revision, 1)
  data.replace([{ accountId: 'a', name: 'A' }, { accountId: 'b', name: 'B2' }], item => `${item.accountId}:${item.name}`)
  assert.equal(reloads, 2, 'changed visible content still refreshes its row')
  assert.equal(data.revision, 2)
  data.replace([{ accountId: 'a', name: 'A' }], item => item.accountId)
  assert.equal(reloads, 3)
  assert.equal(data.revision, 3)
})
