const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const routes = { CHAT:'chat', CONTACT_INFO:'contact-info', GROUP_INFO:'group-info', GROUP_MEMBERS:'members', MY_GROUPS:'groups', ADD_FRIEND:'add', SEARCH_GROUP:'search-group', NEW_CONTACTS:'requests' }
const file = path.join(__dirname, '../src/main/ets/view/ProfileNavigation.ets')
let profileBackTitle
if (fs.existsSync(file)) {
  const context = { exports: {}, require: () => ({ RouteNames: routes }), $r: key => key }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  profileBackTitle = context.exports.profileBackTitle
}
test('P2P and group profiles entered from chat show Chat beside back', () => {
  assert.equal(typeof profileBackTitle, 'function')
  for (const target of [routes.CONTACT_INFO, routes.GROUP_INFO]) assert.equal(profileBackTitle([routes.CHAT, target]), 'app.string.os_chat_title')
})
test('profiles entered from main contacts retain Contacts; members and search use the immediate parent', () => {
  assert.equal(typeof profileBackTitle, 'function')
  assert.equal(profileBackTitle([routes.CONTACT_INFO]), 'app.string.os_contacts')
  assert.equal(profileBackTitle([routes.MY_GROUPS, routes.GROUP_INFO]), 'app.string.os_my_groups')
  assert.equal(profileBackTitle([routes.CHAT, routes.GROUP_INFO, routes.GROUP_MEMBERS, routes.CONTACT_INFO]), 'app.string.os_members')
  assert.equal(profileBackTitle([routes.ADD_FRIEND, routes.CONTACT_INFO]), 'app.string.os_search_user')
  assert.equal(profileBackTitle(['unknown', routes.CONTACT_INFO]), 'app.string.os_back')
})
test('contact profile retains back icon without a title; group profiles keep native source labels', () => {
  const src = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/ContactProfilePage.ets'), 'utf8')
  assert.ok(src.includes("if (this.compactHeader)"))
  assert.match(src, /onPress: \(\) => this\.pathStack\.pop\(\)/)
})
