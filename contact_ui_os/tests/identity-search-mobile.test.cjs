const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')
const identitySearch = read('contact_ui_os/src/main/ets/pages/IdentitySearchPage.ets')
const profile = read('contact_ui_os/src/main/ets/pages/ContactProfilePage.ets')

test('add-friend search result keeps Account ID; mobile is shown only after opening the profile', () => {
  const result = identitySearch.slice(identitySearch.indexOf('  @Builder private result()'), identitySearch.indexOf('  @Builder private history('))
  assert.match(result, /Text\(this\.resultUser \? \$r\('app\.string\.os_search_result_id', this\.resultUser\.accountId\)/)
  assert.match(result, /os_search_result_group_id/)
  assert.doesNotMatch(result, /resultMobile|\.mobile/)
  const identity = profile.slice(profile.indexOf('  @Builder private identity()'), profile.indexOf('  @Builder private action('))
  assert.match(identity, /if \(this\.mobile\(\)\) \{\s*Text\(this\.mobile\(\)\)/)
  assert.doesNotMatch(identity, /os_search_result_id/)
  const methods = profile.slice(profile.indexOf('  private mobile('), profile.indexOf('  private genderLabel('))
  const context = { exports: {} }
  vm.runInNewContext(ts.transpileModule(`export class Page { accountId = 'peer'; state; ${methods} }`, {
    compilerOptions: { module: 1, target: 9 }
  }).outputText, context)
  const page = new context.exports.Page()
  page.state = { user: () => ({ accountId: 'peer', mobile: ' 13800138000 ' }) }
  assert.equal(page.mobile(), '13800138000')
  page.state.user = () => ({ accountId: 'peer' })
  assert.equal(page.mobile(), '')
  page.state.user = () => undefined
  assert.equal(page.mobile(), '')
})
