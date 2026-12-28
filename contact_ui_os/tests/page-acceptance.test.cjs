const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { deferred, settle } = require('./state-harness.cjs')
const { osPersonSearch, compareTeamMembers, personSearchMethod } = require('./person-search-harness.cjs')
const team = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
function compile(body, globals = {}) {
  const context = { exports: {}, ...globals }
  vm.runInNewContext(ts.transpileModule(body, { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  return context.exports
}
function page() {
  const methods = team.slice(team.indexOf('  private async save()'), team.indexOf('  private canSave()'))
  const { Page } = compile(`export class Page { kind='members'; mode='invite'; teamId='B'; selected=['new']; activePage=true;
    state; pathStack={pop:()=>{}}; ${methods} }`)
  return new Page()
}
test('a new group network failure never replaces selection with previous group failure IDs', async () => {
  const p = page()
  p.state = { invites: () => true, failedInviteeAccountIds: ['old'], onInviteMembers: async () => false }
  await p.save()
  assert.deepEqual(Array.from(p.selected), ['new'])
})
test('partial failures retain only IDs attempted by this submission', async () => {
  const p = page(); p.selected = ['new', 'retry']
  p.state = { invites: () => true, failedInviteeAccountIds: ['old', 'retry'], onInviteMembers: async () => false }
  await p.save()
  assert.deepEqual(Array.from(p.selected), ['retry'])
})
test('member search matches the same alias-first identity shown by its row', () => {
  const method = team.slice(team.indexOf('  refreshLists()'), team.indexOf('  private listsPage()'))
  const sectionRows = compile(fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ContactSectionRows.ets'), 'utf8'))
  const { Page } = compile(`export class Page { query='Alice'; teamId='B'; kind='members'; ui={language:'en'}; state; friends={replace:()=>{}};
    members={replace:v=>{this.rows=v}}; groups={replace:()=>{}}; rows=[]; listsPage(){return true}; compareNames(){return 0}; ${personSearchMethod(team)} ${method} }`,
    { osPersonSearch, createContactIndexStrategy: () => ({ project: (items, name) => ({ rows: sectionRows.contactSectionRows(items, item => name(item).charAt(0)) }) }),
      compareTeamMembers, osJoinedTeams: () => [], V2NIMTeamMemberRole: { V2NIM_TEAM_MEMBER_ROLE_OWNER: 1, V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2, V2NIM_TEAM_MEMBER_ROLE_NORMAL: 0 } })
  const p = new Page()
  const member = { accountId: 'id', teamId: 'B', inTeam: true, teamNick: 'Different', memberRole: 0 }
  p.state = { currentAccountId: 'self', userIndex: new Map(), friendIndex: new Map([['id', { alias: 'Alice' }]]),
    user: () => undefined, friend: () => ({ alias: 'Alice' }),
    member: () => undefined, members: [member], sortedFriends: () => [], teams: [], name: () => 'Alice' }
  p.refreshLists()
  assert.equal(p.rows[0], member)
})
test('a hidden group page ignores a late detail query completion', async () => {
  const begin = team.indexOf('  private async loadGroupInfo(')
  assert.ok(begin >= 0, 'group detail needs a guarded page query')
  const methods = team.slice(begin, team.indexOf('  private toggle(', begin))
  const { Page } = compile(`export class Page { activePage=true; groupInfoGeneration=0; groupInfoLoading=false;
    teamId='g'; state; ${methods} }`)
  const p = new Page(), pending = deferred()
  p.state = { onLoadTeam: () => pending.promise }
  const job = p.loadGroupInfo(); p.activePage = false; p.groupInfoGeneration++
  pending.resolve(); await job
  assert.equal(p.groupInfoLoading, true)
})
test('request status labels distinguish expired and direct-add from pending', () => {
  const file = path.join(__dirname, '../src/main/ets/view/ContactApplicationStatus.ets')
  assert.ok(fs.existsSync(file), 'exact native application status presentation is required')
  const enums = {
    V2NIMFriendAddApplicationStatus: { V2NIM_FRIEND_ADD_APPLICATION_STATUS_INIT: 0, V2NIM_FRIEND_ADD_APPLICATION_STATUS_AGREED: 1,
      V2NIM_FRIEND_ADD_APPLICATION_STATUS_REJECTED: 2, V2NIM_FRIEND_ADD_APPLICATION_STATUS_EXPIRED: 3, V2NIM_FRIEND_ADD_APPLICATION_STATUS_DIRECT_ADD: 4 },
    V2NIMTeamJoinActionStatus: { V2NIM_TEAM_JOIN_ACTION_STATUS_INIT: 0, V2NIM_TEAM_JOIN_ACTION_STATUS_AGREED: 1,
      V2NIM_TEAM_JOIN_ACTION_STATUS_REJECTED: 2, V2NIM_TEAM_JOIN_ACTION_STATUS_EXPIRED: 3 }
  }
  const labels = compile(fs.readFileSync(file, 'utf8'), { require: () => enums, $r: key => key })
  assert.equal(labels.friendApplicationStatus(3), 'app.string.os_expired')
  assert.equal(labels.friendApplicationStatus(4), 'app.string.os_added')
  assert.equal(labels.friendApplicationStatus(0), 'app.string.os_pending')
  assert.equal(labels.teamApplicationStatus(1), 'app.string.os_accepted')
  assert.equal(labels.teamApplicationStatus(2), 'app.string.os_declined')
  assert.equal(labels.teamApplicationStatus(3), 'app.string.os_expired')
  assert.equal(labels.teamApplicationStatus(99), 'app.string.os_processed')
})
test('empty lists distinguish loading, failure with retry, and real empty success', () => {
  const src = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ContactWidgets.ets'), 'utf8')
  const begin = src.indexOf('export struct ContactListEmpty')
  assert.ok(begin >= 0, 'shared empty rendering must expose failure and retry')
  const body = src.slice(begin).replace('export struct', 'export class').replace(/@(?:Param|Event)\s+/g, '')
  const calls = []
  const { ContactListEmpty } = compile(body, { OsEmpty: props => calls.push(props), $r: key => key })
  const p = new ContactListEmpty(); p.title = 'No requests'; p.failed = true; let retries = 0; p.onRetry = () => retries++
  p.build(); assert.equal(calls.at(-1).title, 'app.string.os_load_failed'); assert.equal(calls.at(-1).retry, true)
  calls.at(-1).onRetry(); assert.equal(retries, 1)
  p.loading = true; p.build(); assert.equal(calls.at(-1).loading, true)
  p.loading = false; p.failed = false; p.build(); assert.equal(calls.at(-1).title, 'No requests'); assert.equal(calls.at(-1).retry, false)
})

function routePage() {
  const begin = team.indexOf('  private open(route:')
  assert.ok(begin >= 0, 'joined teams need a direct chat route independent of existing conversations')
  const open = team.slice(begin, team.indexOf('  private closeGroup(', begin))
  const retryBegin = team.indexOf('  private retryConversationSettings(')
  assert.ok(retryBegin >= 0, 'failed group conversation settings need a visible retry')
  const retry = team.slice(retryBegin, team.indexOf('  private toggle(', retryBegin))
  const load = team.slice(team.indexOf('  private async loadGroupInfo('), retryBegin)
  const save = team.slice(team.indexOf('  private async save()'), team.indexOf('  private canSave()'))
  class ChatRouteParams { constructor(conversationId) { this.conversationId = conversationId } }
  class ContactRouteParams { constructor(accountId, teamId) { this.accountId = accountId; this.teamId = teamId } }
  const calls = []
  const routeNames = { CHAT: 'OsChat', GROUP_PROFILE: 'OsGroupProfile', CONTACT_INFO: 'OsContactInfo',
    MESSAGE_PINS: 'OsMessagePins', MESSAGE_SEARCH: 'OsMessageSearch', SHARED_MEDIA: 'OsSharedMedia', SHARED_FILES: 'OsSharedFiles' }
  const navigation = compile(fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ProfileNavigation.ets'), 'utf8'),
    { require: () => ({ RouteNames: routeNames, ChatRouteParams }), $r: key => key })
  const core = { sdk: { conversationIdUtil: { teamConversationId: id => 'native-team:' + id,
    superTeamConversationId: id => 'native-super:' + id } } }
  const types = { V2NIM_TEAM_TYPE_NORMAL: 1, V2NIM_TEAM_TYPE_SUPER: 2 }
  const ids = compile(fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamConversationId.ets'), 'utf8'),
    { require: name => name.includes('chat_core_os') ? { ChatCore: core } : { V2NIMTeamType: types } })
  const { Page } = compile(`export class Page { activePage=true; kind='info'; teamId='g'; state;groupInfoGeneration=0;groupInfoLoading=false;
    conversationSettings={attach:(...args)=>calls.push(['attach',...args])};
    pathStack={getAllPathName:()=>[],pushPathByName:(...args)=>calls.push(['push',...args]),pop:()=>calls.push(['pop'])};
    groupName='New group';groupIntro='';selected=['friend']; ${open} ${load} ${retry} ${save} }`,
  { calls, ChatRouteParams, ContactRouteParams, RouteNames: routeNames,
    openProfileChat: navigation.openProfileChat, openContactProfile: navigation.openContactProfile,
    teamCreationParams: (name,intro,avatar)=>({name,intro,avatar,teamType:1}), ChatCore: core, teamConversationId: ids.teamConversationId, V2NIMTeamType: types })
  return { page: new Page(), calls, ChatRouteParams, ContactRouteParams }
}
test('joined group without an existing conversation opens chat using native conversation identity', () => {
  const h = routePage()
  h.page.openTeam({ teamId: 'new-group', isValidTeam: true })
  assert.equal(h.calls[0][1], 'OsChat')
  assert.ok(h.calls[0][2] instanceof h.ChatRouteParams)
  assert.equal(h.calls[0][2].conversationId, 'native-team:new-group')
})
test('an unjoined search result continues to open public profile rather than chat', () => {
  const h = routePage()
  h.page.openTeam({ teamId: 'public', isValidTeam: false })
  assert.equal(h.calls[0][1], 'OsGroupProfile')
  assert.ok(h.calls[0][2] instanceof h.ContactRouteParams)
  assert.equal(h.calls[0][2].teamId, 'public')
})
test('retry reattaches the visible group settings with its native type and ignores a hidden page', () => {
  const h = routePage(); h.page.state = { team: () => ({ teamId: 'g', teamType: 2, isValidTeam: true }) }
  h.page.retryConversationSettings()
  assert.deepEqual(Array.from(h.calls[0]), ['attach', 'g', 2])
  h.page.activePage = false; h.page.retryConversationSettings()
  assert.equal(h.calls.length, 1)
})
test('Open group on an already joined public profile uses the same native chat route', () => {
  const h = routePage()
  h.page.state = { team: () => ({ teamId: 'g', isValidTeam: true }) }
  assert.equal(typeof h.page.openJoinedTeam, 'function', 'public profile needs the joined chat action')
  h.page.openJoinedTeam()
  assert.equal(h.calls[0][1], 'OsChat')
  assert.equal(h.calls[0][2].conversationId, 'native-team:g')
})
test('public join result enters chat only after the native team confirms current membership', async () => {
  const h = routePage(); let valid = false
  h.page.state = { onJoinTeam: async () => true, team: () => ({ teamId: 'g', isValidTeam: valid }) }
  assert.equal(typeof h.page.joinPublicTeam, 'function', 'public join must check the native result before navigation')
  await h.page.joinPublicTeam()
  assert.equal(h.calls.length, 0, 'an approval-pending application must not open chat')
  valid = true
  await h.page.joinPublicTeam()
  assert.equal(h.calls[0][1], 'OsChat')
  assert.equal(h.calls[0][2].conversationId, 'native-team:g')
  h.page.activePage = false
  await h.page.joinPublicTeam()
  assert.equal(h.calls.length, 1, 'a hidden public profile must not navigate')
})
test('joined normal and super teams select the matching native conversation identity', () => {
  for (const [teamType, prefix] of [[1, 'native-team:'], [2, 'native-super:']]) {
    const h = routePage()
    h.page.openTeam({ teamId: 'same-id', teamType, isValidTeam: true })
    assert.equal(h.calls[0][1], 'OsChat')
    assert.equal(h.calls[0][2].conversationId, prefix + 'same-id')
  }
})
test('chat search and shared routes retain native normal versus super identity in parameters', () => {
  for (const [teamType, prefix] of [[1, 'native-team:'], [2, 'native-super:']]) {
    for (const route of ['OsChat', 'OsMessageSearch', 'OsSharedMedia', 'OsSharedFiles']) {
      const h = routePage(); h.page.state = { team: () => ({ teamType }) }
      h.page.open(route)
      assert.equal(h.calls[0][1], route)
      assert.equal(h.calls[0][2].conversationId, prefix + 'g')
      assert.equal(h.page.conversationId(), h.calls[0][2].conversationId, 'shared statistics and route parameters must use one identity')
      if (route === 'OsChat') { assert.ok(h.calls[0][2] instanceof h.ChatRouteParams) }
      else { assert.equal(h.calls[0][2].teamId, 'g') }
    }
  }
})
test('cold SUPER detail waits for native team type before binding settings and shared statistics', async () => {
  const h = routePage(), pending = deferred(); let native
  h.page.state = { team: () => native, onLoadTeam: () => pending.promise,
    loadSharedContent: id => h.calls.push(['shared', id]) }
  const task = h.page.loadGroupInfo()
  assert.equal(h.calls.length, 0)
  native = { teamId: 'g', teamType: 2, isValidTeam: true }
  pending.resolve(); await task
  assert.deepEqual(Array.from(h.calls[0]), ['shared', 'native-super:g'])
  assert.deepEqual(Array.from(h.calls[1]), ['attach', 'g', 2])
  assert.equal(h.page.groupInfoLoading, false)
})
test('cached NORMAL detail binds its unchanged native identity after the current query completes', async () => {
  const h = routePage(), pending = deferred()
  h.page.state = { team: () => ({ teamId: 'g', teamType: 1, isValidTeam: true }), onLoadTeam: () => pending.promise,
    loadSharedContent: id => h.calls.push(['shared', id]) }
  const task = h.page.loadGroupInfo(); assert.equal(h.calls.length, 0)
  pending.resolve(); await task
  assert.deepEqual(Array.from(h.calls[0]), ['shared', 'native-team:g'])
  assert.deepEqual(Array.from(h.calls[1]), ['attach', 'g', 1])
})
test('old detail completion cannot rebind settings or shared content of a newer page generation', async () => {
  const h = routePage(), first = deferred(), second = deferred(); let call = 0
  h.page.state = { team: () => ({ teamId: 'g', teamType: 2, isValidTeam: true }),
    onLoadTeam: () => (++call === 1 ? first.promise : second.promise), loadSharedContent: id => h.calls.push(['shared', id]) }
  const old = h.page.loadGroupInfo(), current = h.page.loadGroupInfo()
  second.resolve(); await current; const count = h.calls.length
  assert.equal(count, 2)
  first.resolve(); await old; assert.equal(h.calls.length, count)
})
test('settings retry never binds a guessed normal conversation when the native team is unknown', () => {
  const h = routePage(); h.page.state = { team: () => undefined }
  h.page.retryConversationSettings()
  assert.equal(h.calls.length, 0)
})
test('group Mark opens the native message pin list with the exact normal or super conversation identity', () => {
  for (const [teamType, prefix] of [[1, 'native-team:'], [2, 'native-super:']]) {
    const h = routePage(); h.page.state = { team: () => ({ teamType }) }
    h.page.open('OsMessagePins')
    assert.equal(h.calls[0][1], 'OsMessagePins')
    assert.ok(h.calls[0][2] instanceof h.ChatRouteParams)
    assert.equal(h.calls[0][2].conversationId, prefix + 'g')
  }
})

test('my profile edits native fields inline, uses a date picker for birthday and does not duplicate the account id row', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/ContactPages.ets'), 'utf8')
  const begin = source.indexOf('  @Builder private ownProfile()')
  const end = source.indexOf('  @Builder private formPage()', begin)
  const body = source.slice(begin, end)
  assert.ok(begin >= 0 && end > begin)
  for (const field of ['name', 'sign', 'mobile', 'email', 'birthday', 'gender']) {
    assert.ok(body.includes(`this.openEdit('${field}')`), 'my profile should edit ' + field + ' on the current page')
  }
  assert.equal(body.includes('this.edit('), false, 'my profile must not navigate to a separate edit page')
  assert.ok(source.includes('showDatePickerDialog'), 'birthday should be chosen from a date picker')
  assert.equal(body.includes('os_account_id'), false, 'identity already shows the account id')
})
