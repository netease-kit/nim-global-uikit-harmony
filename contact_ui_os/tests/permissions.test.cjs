const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { harness } = require('./state-harness.cjs')
const { ContactState } = harness()
function fixture(myRole) {
  const state = new ContactState()
  state.currentAccountId = 'self'
  state.teams = [{ teamId: 'group', inviteMode: 0, updateInfoMode: 0 }]
  state.members = [
    { teamId: 'group', accountId: 'owner', memberRole: 1, inTeam: true },
    { teamId: 'group', accountId: 'manager', memberRole: 2, inTeam: true },
    { teamId: 'group', accountId: 'member', memberRole: 0, inTeam: true },
    { teamId: 'group', accountId: 'removed', memberRole: 0, inTeam: false }
  ]
  if (myRole !== undefined) state.members.push({ teamId: 'group', accountId: 'self', memberRole: myRole, inTeam: true })
  return state
}
test('administrator cannot manage owner, peer administrator, or self', () => {
  const state = fixture(2)
  assert.equal(state.managesMember('group', 'owner'), false)
  assert.equal(state.managesMember('group', 'manager'), false)
  assert.equal(state.managesMember('group', 'self'), false)
  assert.equal(state.managesMember('group', 'member'), true)
  assert.equal(state.managesMember('group', 'removed'), false)
})
test('owner can manage administrators but cannot target missing members', () => {
  const state = fixture(1)
  assert.equal(state.owner('group'), true)
  assert.equal(state.managesMember('group', 'manager'), true)
  assert.equal(state.managesMember('group', 'unknown'), false)
  assert.equal(state.managesMember('other-group', 'member'), false)
})
test('ordinary member follows native invite and update-info rules independently', () => {
  const state = fixture(0)
  assert.equal(state.edits('group'), false)
  assert.equal(state.invites('group'), false)
  state.teams[0].updateInfoMode = 1
  assert.equal(state.edits('group'), true)
  assert.equal(state.invites('group'), false)
  state.teams[0].inviteMode = 1
  assert.equal(state.invites('group'), true)
  assert.equal(state.manages('group'), false)
  assert.equal(state.managesMember('group', 'member'), false)
})
test('public rules never give non-members management or editing rights', () => {
  const state = fixture(undefined)
  state.teams[0].inviteMode = 1
  state.teams[0].updateInfoMode = 1
  assert.equal(state.invites('group'), false)
  assert.equal(state.edits('group'), false)
  assert.equal(state.owner('group'), false)
  assert.equal(state.manages('group'), false)
})

test('shared totals stay unknown until a successful complete local result exists', () => {
  const state = fixture(0)
  assert.equal(state.sharedCount('conversation', 1), undefined)
  state.sharedMessages.set('conversation', [])
  assert.equal(state.sharedCount('conversation', 1), undefined)
  state.sharedQueryComplete.add('conversation')
  assert.equal(state.sharedCount('conversation', 1), 0)
  state.sharedLoading.add('conversation')
  assert.equal(state.sharedCount('conversation', 1), undefined)
  state.sharedLoading.delete('conversation')
  state.sharedFailed.add('conversation')
  assert.equal(state.sharedCount('conversation', 1), undefined)
})
test('shared totals derive each type from native messages and isolate conversations', () => {
  const state = fixture(0)
  state.sharedMessages.set('conversation', [{ messageType: 1 }, { messageType: 1 }, { messageType: 3 }, { messageType: 6 }, { messageType: 0 }])
  state.sharedQueryComplete.add('conversation')
  assert.equal(state.sharedCount('conversation', 1), 2)
  assert.equal(state.sharedCount('conversation', 3), 1)
  assert.equal(state.sharedCount('conversation', 6), 1)
  assert.equal(state.sharedCount('other', 1), undefined)
})

test('5000 contacts sort projects names once and keeps native references within a first-frame CPU budget', () => {
  const state = new ContactState()
  let reads = 0
  const names = ['Zora', 'Alice', 'Brian', 'Dina', 'Eva', 'Chen', '123', '阿明']
  state.friends = Array.from({ length: 5000 }, (_, index) => {
    const id = `user-${index}`
    return { accountId: id, userProfile: { accountId: id, get name() { reads++; return `${names[index % names.length]} ${5000 - index}` } } }
  })
  const before = performance.now()
  const result = state.sortedFriends('')
  const elapsed = performance.now() - before
  assert.equal(result.length, 5000)
  assert.equal(new Set(result).size, 5000)
  assert.equal(reads, 5000, 'sort comparator must never re-project a native display name')
  assert.ok(result.every(friend => state.friends.includes(friend)), 'list must retain native objects')
  assert.equal(result[0].userProfile.name.startsWith('Alice'), true)
  assert.ok(/^\d|^阿/.test(result.at(-1).userProfile.name), '# bucket sorts last')
  assert.ok(elapsed < 250, `5000 native contacts took ${elapsed.toFixed(1)} ms (budget 250 ms)`)
  console.log(`5000 native contacts: ${elapsed.toFixed(1)} ms; ${reads - 2} name projections before assertions`)
})
test('contact search and sorting honor alias before native profile and do not mutate source order', () => {
  const state = new ContactState()
  const alice = { accountId: 'alice', alias: 'Zed', userProfile: { accountId: 'alice', name: 'Alice' } }
  const bob = { accountId: 'bob' }
  state.friends = [alice, bob]
  state.users = [{ accountId: 'bob', name: 'Brian' }]
  assert.deepEqual(Array.from(state.sortedFriends('')).map(item => item.accountId), ['bob', 'alice'])
  assert.equal(state.friends[0], alice)
  assert.equal(state.sortedFriends('zed')[0], alice)
  assert.equal(state.sortedFriends('ALICE')[0], alice, 'account ID remains searchable')
})

test('new group draft clears a previous flow avatar', () => {
  const state = new ContactState()
  state.pendingTeamAvatar = 'file://previous-group-avatar'
  state.resetCreateTeamDraft()
  assert.equal(state.pendingTeamAvatar, '')
})
test('leave group is unavailable until native self-role is known and never offered to owner', () => {
  const state = fixture(undefined)
  assert.equal(state.canLeaveTeam('group'), false)
  state.members.push({ teamId: 'group', accountId: 'self', memberRole: 1, inTeam: true })
  assert.equal(state.canLeaveTeam('group'), false)
  state.members[state.members.length - 1] = { teamId: 'group', accountId: 'self', memberRole: 2, inTeam: true }
  assert.equal(state.canLeaveTeam('group'), true)
  assert.equal(state.canLeaveTeam('other-group'), false)
})

test('lazy data source retains native items and notifies registered listeners exactly once', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/state/ContactDataSource.ets'), 'utf8')
  const dataModule = { exports: {} }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText,
    { exports: dataModule.exports })
  const data = new dataModule.exports.ContactDataSource()
  let reloads = 0
  const listener = { onDataReloaded() { reloads++ } }
  data.registerDataChangeListener(listener)
  data.registerDataChangeListener(listener)
  const first = { accountId: 'a' }
  const second = { accountId: 'b' }
  data.replace([first, second])
  assert.equal(data.totalCount(), 2)
  assert.equal(data.getData(0), first)
  assert.equal(data.getData(1), second)
  assert.equal(reloads, 1)
  assert.equal(data.revision, 1)
  data.replace([second])
  assert.equal(data.totalCount(), 1)
  assert.equal(data.getData(0), second)
  assert.equal(reloads, 2)
  assert.equal(data.revision, 2, 'entity replacement changes keys so native plain objects refresh visible rows')
  data.unregisterDataChangeListener(listener)
  data.replace([])
  assert.equal(data.totalCount(), 0)
  assert.equal(reloads, 2)
})
