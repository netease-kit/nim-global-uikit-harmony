const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js')
const tick = () => new Promise(resolve => setImmediate(resolve))
const deferred = () => { let resolve, reject; const promise = new Promise((yes, no) => { resolve = yes; reject = no }); return { promise, resolve, reject } }
function fixture(local = true) {
  const events = new Map(), teamEvents = new Map(), pages = [], deletes = [], checks = [], teams = new Map()
  let account = 'owner', deleteError = false
  const wire = listeners => ({ on: (name, callback) => listeners.set(name, callback), off: (name, callback) => { if (listeners.get(name) === callback) listeners.delete(name) } })
  const service = mode => ({ ...wire(events), getConversationList: () => { const pending = deferred(); pages.push(pending); return pending.promise },
    getUnreadCountByFilter: async () => 0, deleteConversation: async id => { deletes.push([mode, id]); if (deleteError) throw Error('offline') } })
  const core = { localConversation: local, sdk: { loginService: { getLoginUser: () => account },
    localConversationService: service('local'), conversationService: service('cloud'),
    teamService: { ...wire(teamEvents), getTeamInfo: async (id, type) => { checks.push([id, type]); const value = teams.get(id); if (value instanceof Error) throw value; return value?.promise ? value.promise : value } },
    conversationIdUtil: { parseConversationTargetId: id => id.split('|')[2], teamConversationId: id => `${account}|2|${id}`, superTeamConversationId: id => `${account}|3|${id}` } } }
  const enums = { V2NIMConversationType: { V2NIM_CONVERSATION_TYPE_P2P: 1, V2NIM_CONVERSATION_TYPE_TEAM: 2, V2NIM_CONVERSATION_TYPE_SUPER_TEAM: 3 }, V2NIMTeamType: { V2NIM_TEAM_TYPE_NORMAL: 1, V2NIM_TEAM_TYPE_SUPER: 2 } }
  const cache = new Map()
  function load(file) {
    file = path.resolve(file); if (cache.has(file)) return cache.get(file)
    const context = { exports: {}, require: name => name === '@nimsdk/base' ? enums : name === '@nimkit-overseas/chat_core_os' ? { ChatCore: core } : load(path.join(path.dirname(file), name + '.ets')),
      ObservedV2: value => value, Trace: () => {}, Computed: () => {}, console }
    vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { module: 1, target: 7, experimentalDecorators: true } }).outputText, context)
    cache.set(file, context.exports); return context.exports
  }
  const { ConversationState } = load(path.join(__dirname, '../src/main/ets/state/ConversationState.ets'))
  const state = new ConversationState()
  const row = (id, type = 2, sortOrder = 1) => ({ conversationId: `${account}|${type}|${id}`, type, sortOrder, unreadCount: 0, name: id })
  const ids = () => Array.from(state.items, item => item.conversation.conversationId)
  async function page(items, finished = true, offset = 0) { assert.ok(pages.length, 'list query must be pending'); pages.shift().resolve({ conversationList: items, finished, offset }); await tick() }
  function emit(name, team) { const listener = teamEvents.get(name); assert.equal(typeof listener, 'function', `missing SDK ${name} subscription`); listener(team) }
  return { state, core, teams, checks, deletes, events, teamEvents, pages, row, ids, page, emit, failDelete: () => { deleteError = true }, account: value => { account = value } }
}
for (const local of [true, false]) {
  test(`${local ? 'local' : 'cloud'} pages hide only SDK-confirmed unavailable groups and preserve SDK object identity`, async () => {
    const h = fixture(local), p2p = h.row('friend', 1), valid = h.row('joined'), gone = h.row('dismissed'), superGone = h.row('super', 3)
    h.teams.set('joined', { isValidTeam: true }); h.teams.set('dismissed', { isValidTeam: false }); h.teams.set('super', { isValidTeam: false })
    h.state.attach(); await h.page([p2p, valid, gone, superGone])
    assert.deepEqual(h.ids(), [p2p.conversationId, valid.conversationId]); assert.equal(h.state.items.find(item => item.conversation.conversationId === valid.conversationId).conversation, valid)
    assert.deepEqual(h.checks, [['joined', 1], ['dismissed', 1], ['super', 2]]); assert.deepEqual(h.deletes, [], 'initial validation must not delete history or SDK conversations'); h.state.detach()
  })
  test(`${local ? 'local' : 'cloud'} leave and dismiss events use the matching SDK conversation service`, async () => {
    const h = fixture(local), row = h.row('owned'); h.teams.set('owned', { isValidTeam: true }); h.state.attach(); await h.page([row])
    h.emit('onTeamLeft', { teamId: 'owned', teamType: 1 }); await tick()
    assert.deepEqual(h.deletes, [[local ? 'local' : 'cloud', row.conversationId]]); assert.deepEqual(h.ids(), [])
    const another = h.row('another'); h.teams.set('another', { isValidTeam: true }); h.events.get('onConversationCreated')(another); await tick()
    h.emit('onTeamDismissed', { teamId: 'another', teamType: 1 }); await tick(); assert.deepEqual(h.ids(), [])
    h.state.detach(); assert.equal(h.teamEvents.size, 0, 'detach releases both team subscriptions')
  })
}
test('failed and unknown team queries preserve rows without deleting SDK conversations', async () => {
  const h = fixture(); h.teams.set('offline', Error('offline')); h.state.attach(); const rows = [h.row('offline'), h.row('unknown')]; await h.page(rows)
  assert.deepEqual(h.ids(), rows.map(row => row.conversationId)); assert.deepEqual(h.deletes, []); h.state.detach()
})
test('a slow group query does not delay the P2P rows in the same page', async () => {
  const h = fixture(), wait = deferred(); h.teams.set('slow', wait); const friend = h.row('friend', 1), team = h.row('slow'); h.state.attach(); await h.page([friend, team])
  assert.deepEqual(h.ids(), [friend.conversationId]); wait.resolve({ isValidTeam: false }); await tick(); assert.deepEqual(h.ids(), [friend.conversationId]); h.state.detach()
})
test('created and changed events validate group availability instead of resurrecting invalid rows', async () => {
  const h = fixture(); h.state.attach(); await h.page([]); h.teams.set('gone', { isValidTeam: false }); h.events.get('onConversationCreated')(h.row('gone')); await tick(); assert.deepEqual(h.ids(), [])
  h.teams.set('joined', { isValidTeam: true }); const row = h.row('joined'); h.events.get('onConversationCreated')(row); await tick(); assert.deepEqual(h.ids(), [row.conversationId])
  h.teams.set('joined', { isValidTeam: false }); h.events.get('onConversationChanged')([row]); await tick(); assert.deepEqual(h.ids(), []); h.state.detach()
})
test('a late validation response cannot resurrect a deleted row or overwrite a newer update', async () => {
  const h = fixture(), old = deferred(); h.state.attach(); await h.page([]); h.teams.set('race', old); h.events.get('onConversationCreated')(h.row('race'))
  h.events.get('onConversationDeleted')(['owner|2|race']); old.resolve({ isValidTeam: true }); await tick(); assert.deepEqual(h.ids(), [])
  const obsolete = deferred(); h.teams.set('race', obsolete); h.events.get('onConversationCreated')(h.row('race')); h.teams.set('race', { isValidTeam: true }); const latest = h.row('race', 2, 9)
  h.events.get('onConversationChanged')([latest]); await tick(); obsolete.resolve({ isValidTeam: false }); await tick(); assert.equal(h.state.items[0].conversation, latest); h.state.detach()
})
test('leave deletion failure preserves the old row, and late account callbacks never enter the new session', async () => {
  const h = fixture(), row = h.row('valid'); h.teams.set('valid', { isValidTeam: true }); h.state.attach(); await h.page([row]); h.failDelete(); h.emit('onTeamLeft', { teamId: 'valid', teamType: 1 }); await tick(); assert.deepEqual(h.ids(), [row.conversationId])
  const pending = deferred(); h.teams.set('pending', pending); h.events.get('onConversationCreated')(h.row('pending')); h.state.detach(); h.account('other'); h.state.attach(); await h.page([]); pending.resolve({ isValidTeam: true }); await tick(); assert.deepEqual(h.ids(), []); h.state.detach()
})
test('a fully filtered page still advances to the next SDK page', async () => {
  const h = fixture(); h.teams.set('gone', { isValidTeam: false }); h.state.attach(); await h.page([h.row('gone')], false, 50); assert.equal(h.pages.length, 1)
  const valid = h.row('next'); h.teams.set('next', { isValidTeam: true }); await h.page([valid], true, 100); assert.deepEqual(h.ids(), [valid.conversationId]); h.state.detach()
})
test('a later page can invalidate an already displayed group without retaining the baseline row', async () => {
  const h = fixture(), row = h.row('now-gone'); h.teams.set('now-gone', { isValidTeam: true }); h.state.attach(); await h.page([row], false, 50)
  const next = h.state.loadMore(); h.teams.set('now-gone', { isValidTeam: false }); await h.page([row], true, 100); await next
  assert.deepEqual(h.ids(), []); h.state.detach()
})
