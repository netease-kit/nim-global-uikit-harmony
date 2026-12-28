const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js')
const tick = () => new Promise(resolve => setImmediate(resolve))
const deferred = () => { let resolve; const promise = new Promise(yes => { resolve = yes }); return { promise, resolve } }
function fixture(local = true) {
  const listeners = new Map(), calls = []
  let account = 'owner', team = { isValidTeam: false }, members = [{ accountId: 'owner', inTeam: false }], error = false, deletionError = false, cloudTeam = { isValidTeam: true }
  const core = { localConversation: local, sdk: { loginService: { getLoginUser: () => account }, conversationIdUtil: { parseConversationTargetId: id => id.split('|')[2], parseConversationType: id => +id.split('|')[1] },
    teamService: { on: (key, fn) => listeners.set(key, fn), off: key => listeners.delete(key), getTeamInfo: async () => { if (error) throw error; return team?.promise ? team.promise : team },
      getTeamMemberListByIds: async () => { if (members instanceof Error) throw members; return members?.promise ? members.promise : members }, getTeamInfoFromCloud: async () => { calls.push(['cloud-team']); if (cloudTeam instanceof Error) throw cloudTeam; return cloudTeam } },
    localConversationService: { deleteConversation: async (...args) => { calls.push(['local-delete', ...args]); if (deletionError) throw Error('offline') } },
    conversationService: { deleteConversation: async (...args) => { calls.push(['cloud-delete', ...args]); if (deletionError) throw Error('offline') } } } }
  const context = { exports: {}, require: name => name === '@nimkit-overseas/chat_core_os' ? { ChatCore: core } : { V2NIMConversationType: { V2NIM_CONVERSATION_TYPE_P2P: 1, V2NIM_CONVERSATION_TYPE_TEAM: 2, V2NIM_CONVERSATION_TYPE_SUPER_TEAM: 3 }, V2NIMTeamType: { V2NIM_TEAM_TYPE_NORMAL: 1, V2NIM_TEAM_TYPE_SUPER: 2 }, V2NIMErrorCode: { V2NIM_ERROR_CODE_TEAM_NOT_EXIST: 108404, V2NIM_ERROR_CODE_RESOURCE_NOT_EXIST: 102404 }, V2NIMClearHistoryMode: { V2NIM_CLEAR_HISTORY_MODE_LOCAL: 1 } }, ObservedV2: v => v, Trace: () => {} }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets/state/GroupExitGuard.ets'), 'utf8'), { compilerOptions: { module: 1, target: 7, experimentalDecorators: true } }).outputText, context)
  return { core, guard: new context.exports.GroupExitGuard(), listeners, calls, setTeam: value => { team = value }, setMembers: value => { members = value }, offline: () => { error = Error('offline') }, queryError: value => { error = value }, setCloud: value => { cloudTeam = value }, failDelete: () => { deletionError = true }, account: value => { account = value } }
}
for (const local of [true, false]) test(`${local ? 'local' : 'cloud'} confirmed exit deletes the SDK conversation with history only after confirmation`, async () => {
  const h = fixture(local); await h.guard.show('owner|2|gone'); assert.equal(h.guard.warning, true); assert.deepEqual(h.calls, [])
  assert.equal(await h.guard.confirm(), true); assert.deepEqual(h.calls, [[local ? 'local-delete' : 'cloud-delete', 'owner|2|gone', true]]); h.guard.hide(); assert.equal(h.listeners.size, 0)
})
test('valid teams, missing self membership and query errors do not trigger destructive cleanup', async () => {
  for (const scenario of ['valid', 'missing', 'offline']) {
    const h = fixture(); if (scenario === 'valid') h.setTeam({ isValidTeam: true }); if (scenario === 'missing') h.setMembers([]); if (scenario === 'offline') h.offline()
    await h.guard.show('owner|2|team'); assert.equal(h.guard.warning, false, scenario); assert.equal(await h.guard.confirm(), false); assert.equal(h.calls.some(call => call[0].endsWith('delete')), false); h.guard.hide()
  }
})
test('a stale invalid cached team with current membership refreshes from cloud instead of exiting', async () => {
  const h = fixture(); h.setMembers([{ accountId: 'owner', inTeam: true }]); await h.guard.show('owner|2|team'); assert.equal(h.guard.warning, false); assert.deepEqual(h.calls, [['cloud-team']]); h.guard.hide()
})
test('leave and dismissal events raise the current chat warning without issuing a premature delete', async () => {
  const h = fixture(); h.setTeam({ isValidTeam: true }); await h.guard.show('owner|2|team')
  h.listeners.get('onTeamLeft')({ teamId: 'another' }); assert.equal(h.guard.warning, false)
  h.listeners.get('onTeamDismissed')({ teamId: 'team' }); assert.equal(h.guard.warning, true); assert.deepEqual(h.calls, []); h.guard.hide()
})
test('a hidden page and account replacement ignore stale status results', async () => {
  for (const change of ['hide', 'account']) {
    const h = fixture(), pending = deferred(); h.setMembers(pending); const task = h.guard.show('owner|2|team'); await tick()
    if (change === 'hide') h.guard.hide(); else h.account('other'); pending.resolve([{ accountId: 'owner', inTeam: false }]); await task
    assert.equal(h.guard.warning, false); assert.equal(await h.guard.confirm(), false); h.guard.hide()
  }
})
test('a rejoin event invalidates an earlier negative membership result', async () => {
  const h = fixture(), pending = deferred(); h.setMembers(pending); const task = h.guard.show('owner|2|team'); await tick()
  h.listeners.get('onTeamJoined')({ teamId: 'team' }); pending.resolve([{ accountId: 'owner', inTeam: false }]); await task; assert.equal(h.guard.warning, false); h.guard.hide()
})
test('failed confirmation retains the warning and concurrent confirmation sends one SDK request', async () => {
  const h = fixture(); await h.guard.show('owner|2|team'); h.failDelete(); assert.equal(await h.guard.confirm(), false); assert.equal(h.guard.warning, true); h.guard.hide()
  const race = fixture(), pending = deferred(); await race.guard.show('owner|2|team'); race.core.sdk.localConversationService.deleteConversation = (...args) => { race.calls.push(['local-delete', ...args]); return pending.promise }; const first = race.guard.confirm(); assert.equal(await race.guard.confirm(), false); assert.equal(race.calls.length, 1); pending.resolve(); assert.equal(await first, true); race.guard.hide()
})

test('an unavailable member query follows the legacy cloud refresh without treating failure as an exit', async () => {
  const h = fixture(); h.setMembers(Error('offline')); await h.guard.show('owner|2|team'); assert.equal(h.guard.warning, false); assert.deepEqual(h.calls, [['cloud-team']]); h.guard.hide()
})

test('a current cloud reply confirming invalidity closes the missing-member gap without guessing from cache', async () => {
  const h = fixture(); h.setMembers([]); h.setCloud({ isValidTeam: false }); await h.guard.show('owner|2|team'); assert.equal(h.guard.warning, true); h.guard.hide()
})
test('only the SDK definitive team-not-exist error can replace an unavailable group result', async () => {
  for (const where of ['local-query', 'cloud-query']) {
    const h = fixture(), gone = Object.assign(Error('team absent'), { code: 108404 });
    if (where === 'local-query') h.queryError(gone); else { h.setMembers([]); h.setCloud(gone) }
    await h.guard.show('owner|2|team'); assert.equal(h.guard.warning, true, where); h.guard.hide()
  }
  const offline = fixture(); offline.setMembers([]); offline.setCloud(Error('network')); await offline.guard.show('owner|2|team'); assert.equal(offline.guard.warning, false); offline.guard.hide()
})
test('local history confirmation completes even when an earlier team event already deleted the conversation', async () => {
  const h = fixture(); let exists = true
  h.core.sdk.localConversationService.deleteConversation = async (id, clear) => { h.calls.push(['local-delete', id, clear]); if (!exists) throw Object.assign(Error('missing row'), { code: 102404 }); exists = false }
  h.core.sdk.messageService = { clearHistoryMessage: async options => { h.calls.push(['clear-local', options.conversationId, options.clearMode]) } }
  await h.core.sdk.localConversationService.deleteConversation('owner|2|team'); await h.guard.show('owner|2|team')
  assert.equal(await h.guard.confirm(), true)
  assert.deepEqual(h.calls, [['local-delete', 'owner|2|team', undefined], ['local-delete', 'owner|2|team', true], ['clear-local', 'owner|2|team', 1]]); h.guard.hide()
})
function pageMethod(name) {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/ChatPage.ets'), 'utf8'), start = source.indexOf(`  private ${name}(`) >= 0 ? source.indexOf(`  private ${name}(`) : source.indexOf(`  private async ${name}(`)
  assert.ok(start >= 0); const body = source.slice(start, source.indexOf('\n  }', start) + 4).replace('private ', '')
  const context = { exports: {}, ChatCore: { sdk: { loginService: { getLoginUser: () => 'owner' } } }, $r: key => key, AlertDialog: { show: () => {} } }
  vm.runInNewContext(ts.transpileModule(`class Page { ${body} }; exports.Page = Page`, { compilerOptions: { module: 1, target: 7 } }).outputText, context)
  return new context.exports.Page()
}
test('a rejoined team invalidates and closes an already shown warning without deleting or navigating', async () => {
  const page = pageMethod('showGroupExitWarning'); let closed = 0
  page.pageVisible = true; page.groupExit = { warning: false }; page.groupExitDialogVisible = true; page.groupExitDialog = { close: () => { closed++ } }; page.showGroupExitWarning()
  assert.equal(closed, 1); assert.equal(page.groupExitDialogVisible, false)
  const confirm = pageMethod('confirmGroupExit'); let deleted = 0, cleared = 0, toasted = 0
  confirm.pageVisible = true; confirm.session = {}; confirm.groupExitDialogVisible = true; confirm.groupExit = { warning: false, busy: false, confirm: async () => { deleted++; return false } }
  confirm.stack = { clear: () => { cleared++ } }; confirm.getUIContext = () => ({ getPromptAction: () => ({ showToast: () => { toasted++ } }) })
  await confirm.confirmGroupExit(); assert.equal(deleted, 0); assert.equal(cleared, 0); assert.equal(toasted, 0)
})
test('a rejoin while confirmation is pending does not clear the recovered chat after await', async () => {
  const page = pageMethod('confirmGroupExit'), pending = deferred(); let cleared = 0, toasted = 0
  page.pageVisible = true; page.session = {}; page.groupExitDialogVisible = true; page.groupExit = { warning: true, busy: false, confirm: () => pending.promise }; page.stack = { clear: () => { cleared++ } }; page.getUIContext = () => ({ getPromptAction: () => ({ showToast: () => { toasted++ } }) })
  const task = page.confirmGroupExit(); page.groupExit.warning = false; pending.resolve(false); await task
  assert.equal(cleared, 0); assert.equal(toasted, 0)
})
