const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { load } = require('./person-search-harness.cjs')
const core = load('OsPersonSearch')
const { osDisplayName } = load('OsIdentity')
function fixture(kind = 'MentionPicker', overrides = {}) {
  const file = kind === 'MentionPicker' ? 'view/MentionPicker.ets' : 'pages/ForwardSelectPage.ets'
  let source = fs.readFileSync(path.join(__dirname, '../src/main/ets', file), 'utf8')
  source = source.slice(source.indexOf('@ComponentV2'), source.indexOf('  @Builder private sectionTitle')) + '\n}'
  source = source.replace('@ComponentV2', '').replace(`export struct ${kind}`, `export class ${kind}`)
    .replace(/@(?:Param|Require|Local|Event)\s*/g, '').replace(/@Monitor\([^\n]*\)\s*/g, '').replace(/@Computed\s*/g, '')
  const calls = [], state = { accountId: 'self', friends: [], conversations: [] }
  const sdk = { loginService: { getLoginUser: () => state.accountId }, friendService: { getFriendByIds: async ids => { calls.push(['friends', ids]); return [] } },
    teamService: { getTeamMemberListByIds: async (id, type, ids) => { calls.push(['members', id, type, ids]); return [] } }, ...overrides }
  const chatCore = { sdk }
  const context = { exports: {}, MessageState: { shared: state }, OsUiState: { shared: {} }, ChatCore: chatCore, ...core, osDisplayName,
    ChatSession: class {}, NavPathStack: class {}, TabsController: class {}, ForwardMode: { NewChat: 'new_chat' }, $r: () => ({ id: 1 }) }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const picker = new context.exports[kind]()
  picker.session = { conversationId: 'team:t', team: { teamId: 't', teamType: 1 }, inputAllowed: true, isGroup: true, mentionStart: 0,
    mentionQuery: '', mentionUsers: [{ accountId: 'alice', name: 'Profile Alice' }], insertMention: () => {} }
  picker.getUIContext = () => ({ getFocusController: () => ({ clearFocus() {} }) })
  return { picker, sdk, state, calls, chatCore }
}
test('转发好友以相同搜索投影筛选隐藏昵称及ID，最近会话保留原名称筛选', () => {
  const { picker, state } = fixture('ForwardSelectPage')
  const friend = { accountId: 'alice-id', alias: 'Work', userProfile: { name: 'Profile Alice' } }
  state.friends = [friend]; state.conversations = [{ conversationId: 'alice-id', name: 'Recent Name' }]
  picker.query = ' ALICE '; assert.equal(picker.friends()[0], friend)
  assert.equal(picker.friendSearch(friend).secondaryText, 'Profile Alice')
  assert.equal(picker.conversations().length, 0)
  picker.query = ' ID '; assert.equal(picker.friendSearch(friend).secondaryText, 'alice-id')
  picker.query = 'work'; assert.equal(picker.friendSearch(friend).secondaryText, '')
  picker.query = ''; assert.equal(picker.friendSearch(friend).primaryText, 'Work')
})
test('@面板从原SDK身份引用匹配备注、群昵称、昵称与ID，空查询保留原展示', async () => {
  const friend = { accountId: 'alice', alias: 'Work' }, member = { accountId: 'alice', teamNick: 'Team Alias' }
  const { picker, sdk } = fixture()
  sdk.friendService.getFriendByIds = async () => [friend]; sdk.teamService.getTeamMemberListByIds = async () => [member]
  picker.sheetOpen = true; await picker.loadIdentities()
  assert.equal(picker.mentionFriends[0], friend); assert.equal(picker.mentionMembers[0], member)
  for (const [query, secondary] of [['work', ''], ['TEAM', 'Team Alias'], ['profile', 'Profile Alice'], ['alice', 'Profile Alice']]) {
    picker.memberFilter = query
    assert.equal(picker.mentionUsers()[0], picker.session.mentionUsers[0]); assert.equal(picker.memberSearch(picker.mentionUsers()[0]).secondaryText, secondary)
    assert.equal(picker.memberSearch(picker.mentionUsers()[0]).primaryText, 'Work')
  }
  picker.memberFilter = ''; assert.equal(picker.memberSearch(picker.mentionUsers()[0]).primaryText, 'Profile Alice')
})
test('@身份补齐每批不超过100；关面板、换会话或换账号后丢弃旧请求', async () => {
  const full = fixture(); full.picker.sheetOpen = true
  full.picker.session.mentionUsers = Array.from({ length: 205 }, (_, i) => ({ accountId: `id${i}` }))
  await full.picker.loadIdentities()
  assert.deepEqual(full.calls.filter(c => c[0] === 'friends').map(c => c[1].length), [100, 100, 5])
  assert.deepEqual(full.calls.filter(c => c[0] === 'members').map(c => c[3].length), [100, 100, 5])
  for (const changed of ['close', 'session', 'account']) {
    let release
    const { picker, sdk, state } = fixture(); picker.sheetOpen = true
    sdk.friendService.getFriendByIds = () => new Promise(resolve => { release = resolve })
    const pending = picker.loadIdentities()
    if (changed === 'close') picker.disappeared()
    if (changed === 'session') picker.session = { ...picker.session, conversationId: 'team:new' }
    if (changed === 'account') state.accountId = 'new-self'
    release([{ accountId: 'alice', alias: 'Stale' }]); await pending
    assert.equal(picker.mentionFriends.length, 0); assert.equal(picker.mentionMembers.length, 0)
  }
})
test('转发和@主次命中共用蓝色高亮组件，@不增加Send按钮', () => {
  for (const file of ['pages/ForwardSelectPage.ets', 'view/MentionPicker.ets']) {
    const source = fs.readFileSync(path.join(__dirname, '../src/main/ets', file), 'utf8')
    assert.match(source, /OsSearchName\(\{/); assert.match(source, /secondaryText:/)
  }
  const mention = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MentionPicker.ets'), 'utf8')
  assert.doesNotMatch(mention, /Button\(/)
})
test('@身份请求失败保留已有SDK好友引用，迟到群成员不覆盖新一轮查询', async () => {
  const cached = { accountId: 'alice', alias: 'Cached Work' }
  const { picker, sdk, state } = fixture(); state.friends = [cached]; picker.sheetOpen = true
  sdk.friendService.getFriendByIds = async () => { throw new Error('offline') }
  sdk.teamService.getTeamMemberListByIds = async () => { throw new Error('offline') }
  await picker.loadIdentities()
  assert.equal(picker.mentionFriends[0], cached)
  picker.memberFilter = 'work'; assert.equal(picker.mentionUsers().length, 1)
  let release
  sdk.friendService.getFriendByIds = async () => []
  let reached
  const memberStarted = new Promise(resolve => { reached = resolve })
  sdk.teamService.getTeamMemberListByIds = () => new Promise(resolve => { release = resolve; reached() })
  const old = picker.loadIdentities(); await memberStarted
  sdk.teamService.getTeamMemberListByIds = async () => [{ accountId: 'alice', teamNick: 'New Team' }]
  await picker.loadIdentities()
  release([{ accountId: 'alice', teamNick: 'Old Team' }]); await old
  assert.equal(picker.mentionMembers[0].teamNick, 'New Team')
})
test('@组件离开后关闭身份生命周期，SDK销毁也视为过期', async () => {
  const { picker, sdk } = fixture(); picker.sheetOpen = true
  picker.aboutToDisappear(); assert.equal(picker.sheetOpen, false)
  picker.sheetOpen = true
  sdk.loginService.getLoginUser = () => { throw new Error('SDK destroyed') }
  assert.equal(picker.identityCurrent(picker.identityGeneration, picker.session, 'self', () => true), false)
})

test('@相同账号SDK重建后拒绝旧实例的迟到SDK引用', async () => {
  let release
  const { picker, sdk, chatCore } = fixture(); picker.sheetOpen = true
  sdk.friendService.getFriendByIds = () => new Promise(resolve => { release = resolve })
  const old = picker.loadIdentities()
  chatCore.sdk = { ...sdk, loginService: { getLoginUser: () => 'self' } }
  release([{ accountId: 'alice', alias: 'Old SDK Work' }]); await old
  assert.equal(picker.mentionFriends.length, 0); assert.equal(picker.mentionMembers.length, 0)
})
