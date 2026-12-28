const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('contacts main entries follow the design order and show friend-request unread on Friend Requests', () => {
  const page = read('contact_ui_os/src/main/ets/pages/ContactPages.ets')
  const labels = ['os_contact_entry_new_label', 'os_contact_entry_group_label',
    'os_contact_entry_verification_label', 'os_contact_entry_blocked_label']
  const positions = labels.map(label => page.indexOf(`this.entry($r('app.string.${label}')`))
  assert.ok(positions.every(position => position >= 0), 'all four entries remain rendered')
  assert.deepEqual(positions, positions.slice().sort((a, b) => a - b), 'New Contacts, Group, Friend Requests, Blocked')
  assert.match(page, /route === RouteNames\.NEW_CONTACTS && this\.state\.friendApplicationUnreadCount > 0/)
  assert.doesNotMatch(page, /route === RouteNames\.ADD_FRIEND && this\.state\.applicationUnreadCount > 0/)
})

test('Contacts entry copy uses My Groups and Verify Messages in all three languages', () => {
  const expected = {
    base: { group: 'My Groups', verify: 'Verify Messages' },
    zh_CN: { group: '我的群组', verify: '验证消息' },
    ar: { group: 'مجموعاتي', verify: 'رسائل التحقق' }
  }
  for (const [language, labels] of Object.entries(expected)) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    const value = name => strings.find(item => item.name === name)?.value
    assert.equal(value('os_contact_entry_group_label'), labels.group, language + ' group entry')
    assert.equal(value('os_contact_entry_verification_label'), labels.verify, language + ' verify entry')
  }
})

test('Verify Messages page separates friend and group requests with two tabs and uses Confirm plus close actions', () => {
  const page = read('contact_ui_os/src/main/ets/pages/ContactPages.ets')
  const requests = page.slice(page.indexOf('  @Builder private requests()'), page.indexOf('  @Builder private teamRequests()'))
  const row = page.slice(page.indexOf('  @Builder private friendRequest('), page.indexOf('  @Builder private requests()'))
  const teamRow = page.slice(page.indexOf('  @Builder private teamRequest('), page.indexOf('  @Builder private friendRequest('))
  assert.ok(requests.length > 0 && row.length > 0 && teamRow.length > 0, 'renders both friend and team request lists and rows')
  assert.match(page, /os_friend_requests_count/, 'title shows the count')
  assert.match(page, /Tabs\(\{ index: this\.requestTab/)
  assert.match(page, /this\.requestTabBuilder\(0, \$r\('app\.string\.os_verify_tab_friend'\)\)/)
  assert.match(page, /this\.requestTabBuilder\(1, \$r\('app\.string\.os_verify_tab_group'\)\)/)
  assert.match(page, /@Builder private requestTabBuilder\(index: number, name: ResourceStr\)/)
  assert.match(page, /os_verify_tab_friend/)
  assert.match(page, /os_verify_tab_group/)
  assert.doesNotMatch(page, /SubTabBarStyle\.of\(\$r\('app\.string\.os_verify_tab/)
  assert.match(page, /ForEach\(this\.state\.teamApplications/)
  assert.match(teamRow, /this\.teamActionText\(application\)/)
  assert.match(page, /os_team_verify_application/)
  assert.match(page, /os_team_verify_invitation/)
  assert.match(teamRow, /onTeamApplication\?\.\(application, true\)/)
  assert.match(teamRow, /onTeamApplication\?\.\(application, false\)/)
  assert.match(teamRow, /app\.media\.os_close/)
  assert.doesNotMatch(row, /postscript/, 'the secondary line shows the account ID, not the request message')
  assert.match(row, /os_search_result_id/)
  assert.match(row, /ContactActionPill\(\{ title: \$r\('app\.string\.os_confirm'\)[^]*?blue: true[^]*?compact: true/)
  assert.match(row, /app\.media\.os_close/)
  assert.match(page, /centered: this\.kind === 'requests'/)
})

test('team verification buttons follow the nimkit pending and actor rules', () => {
  const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
  const vm = require('node:vm')
  const page = read('contact_ui_os/src/main/ets/pages/ContactPages.ets')
  const methods = page.slice(page.indexOf('  private teamRequestPending('), page.indexOf('  private teamActionText('))
  const context = { exports: {},
    V2NIMTeamJoinActionStatus: { V2NIM_TEAM_JOIN_ACTION_STATUS_INIT: 0 },
    V2NIMTeamJoinActionType: { V2NIM_TEAM_JOIN_ACTION_TYPE_APPLICATION: 0, V2NIM_TEAM_JOIN_ACTION_TYPE_INVITATION: 2 } }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    state = { currentAccountId: 'me' }; ${methods}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const p = new context.exports.Page()
  const application = (fields) => ({ actionType: 0, actionStatus: 0, teamId: 'g', ...fields })
  assert.equal(p.teamRequestPending(application({ fromAccountId: 'peer', operatorAccountId: 'peer' })), true)
  assert.equal(p.teamRequestPending(application({ fromAccountId: 'me', operatorAccountId: 'me' })), false)
  assert.equal(p.teamRequestPending(application({ actionType: 2, targetAccountId: 'me', operatorAccountId: 'peer' })), true)
  assert.equal(p.teamRequestPending(application({ actionType: 2, targetAccountId: 'peer', operatorAccountId: 'peer' })), false)
  assert.equal(p.teamRequestPending(application({ actionType: 2, targetAccountId: undefined, operatorAccountId: 'peer' })), true)
  assert.equal(p.teamRequestPending(application({ actionType: 2, targetAccountId: undefined, operatorAccountId: 'me' })), false)
  assert.equal(p.teamRequestPending(application({ fromAccountId: 'peer', actionStatus: 1 })), false)
})

test('Friend Requests title counts only pending incoming requests and hides the count at zero', () => {
  const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
  const vm = require('node:vm')
  const page = read('contact_ui_os/src/main/ets/pages/ContactPages.ets')
  assert.match(page, /return pending > 0 \? \$r\('app\.string\.os_friend_requests_count', pending\.toString\(\)\) :/)
  const methods = page.slice(page.indexOf('  private pendingFriendRequestCount('), page.indexOf('  private fieldMaxLength('))
  const context = { exports: {}, $r: (key, ...args) => ({ key, args }),
    V2NIMFriendAddApplicationStatus: { V2NIM_FRIEND_ADD_APPLICATION_STATUS_INIT: 0 } }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    kind = 'requests'; field = ''; state; ${methods}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const p = new context.exports.Page()
  const request = (applicantAccountId, recipientAccountId, status) => ({ applicantAccountId, recipientAccountId, status })
  p.state = { currentAccountId: 'me', friendApplications: [
    request('a', 'me', 0), request('b', 'me', 0), request('me', 'c', 0), request('d', 'me', 1)
  ] }
  assert.equal(p.pendingFriendRequestCount(), 2)
  let title = p.title()
  assert.equal(title.key, 'app.string.os_friend_requests_count')
  assert.deepEqual(Array.from(title.args), ['2'])
  p.state.friendApplications = [request('d', 'me', 1), request('me', 'c', 0)]
  assert.equal(p.pendingFriendRequestCount(), 0)
  title = p.title()
  assert.equal(title.key, 'app.string.os_friend_requests')
  assert.equal(title.args.length, 0)
  assert.equal(JSON.parse(read('chat_core_os/src/main/resources/base/element/string.json')).string
    .find(item => item.name === 'os_friend_requests')?.value, 'Verify Messages')
})
