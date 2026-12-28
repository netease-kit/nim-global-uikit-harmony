const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { deferred, settle } = require('./state-harness.cjs')
function compile(file, start, end, fields, globals) {
 const source = fs.readFileSync(path.join(__dirname, file), 'utf8'), a = source.indexOf(start)
 assert.ok(a >= 0, `${start} must exist`)
 const context = { exports: {}, ...globals }
 vm.runInNewContext(ts.transpileModule(`export class Page { ${fields}\n${source.slice(a, source.indexOf(end, a))} }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
 return new context.exports.Page()
}
function conversation() {
 let account = 'self'; const calls = [], pending = []
 const sdk = { loginService: { getLoginUser: () => account }, localConversationService: { getConversationListByIds: ids => { calls.push(ids); const d = deferred(); pending.push(d); return d.promise } } }
 sdk.conversationService = sdk.localConversationService
 const core = { sdk, localConversation: true }
 const page = compile('../../conversation_ui_os/src/main/ets/state/ConversationState.ets', '  async refreshTeamAvatars(', '  async refresh():',
  `attached=true; generation=1; accountId='self'; teamAvatarRequest=0; teamAvatarLoading=false; items=[];`,
  { ChatCore: core, V2NIMConversationType: { V2NIM_CONVERSATION_TYPE_TEAM: 2, V2NIM_CONVERSATION_TYPE_SUPER_TEAM: 3 } })
 return { page, calls, pending, core, setAccount: v => account = v }
}
test('returning to conversations refreshes only loaded groups in batches and preserves row identity and pagination', async () => {
 const h = conversation(); h.page.items = Array.from({ length: 106 }, (_, i) => ({ selected: i === 1, conversation: { conversationId: `g${i}`, type: i === 0 ? 1 : i % 2 ? 2 : 3, avatar: 'old' } }))
 const row = h.page.items[1], native = { conversationId: 'g1', type: 2, avatar: 'new' }
 const job = h.page.refreshTeamAvatars(); await settle()
 assert.equal(h.calls.length, 1); assert.equal(h.calls[0].length, 50); assert.equal(h.calls[0].includes('g0'), false)
 await h.page.refreshTeamAvatars(); assert.equal(h.calls.length, 1, 'repeat visibility callback must deduplicate')
 h.pending.shift().resolve([native]); await settle()
 assert.equal(row.conversation, native); assert.equal(row.selected, true); assert.equal(h.page.items.length, 106)
 h.pending.shift().resolve([]); await settle(); h.pending.shift().resolve([]); await job
 assert.deepEqual(h.calls.map(ids => ids.length), [50, 50, 5])
})
test('native event replacements and old account responses win over a stale avatar read', async () => {
 const h = conversation(), row = { conversation: { conversationId: 'g', type: 2, avatar: 'old' } }; h.page.items = [row]
 const job = h.page.refreshTeamAvatars(), newer = { conversationId: 'g', type: 2, avatar: 'event' }; row.conversation = newer
 h.pending.shift().resolve([{ conversationId: 'g', type: 2, avatar: 'stale' }]); await job; assert.equal(row.conversation, newer)
 const next = h.page.refreshTeamAvatars(); h.setAccount('other'); h.pending.shift().resolve([{ conversationId: 'g', type: 2, avatar: 'other' }]); await next
 assert.equal(row.conversation, newer)
})
function chat() {
 const pending = deferred(); let account = 'self'
 const sdk = { loginService: { getLoginUser: () => account }, teamService: { getTeamInfo: async (id, type) => { assert.equal(id, 'g'); assert.equal(type, 2); return pending.promise } },
  conversationIdUtil: { parseConversationTargetId: () => 'g', parseConversationType: () => 3 } }
 const core = { sdk }
 const page = compile('../../message_ui_os/src/main/ets/pages/ChatPage.ets', '  private async refreshTeamAvatar(', '  private inputId(',
  `pageVisible=true; avatarGeneration=0; session={isGroup:true,conversationId:'team:g',team:{avatar:'old'}};`,
  { ChatCore: core, V2NIMConversationType: { V2NIM_CONVERSATION_TYPE_SUPER_TEAM: 3 }, V2NIMTeamType: { V2NIM_TEAM_TYPE_SUPER: 2, V2NIM_TEAM_TYPE_NORMAL: 1 } })
 return { page, pending, setAccount: v => account = v }
}
test('return to a SUPER chat replaces the old team with the native read-back object without needing an SDK event', async () => {
 const h = chat(), native = { teamId: 'g', avatar: 'new', memberCount: 2 }, job = h.page.refreshTeamAvatar()
 h.pending.resolve(native); await job; assert.equal(h.page.session.team, native)
})
test('hidden chat and a newer team event cannot be overwritten by a late avatar read-back', async () => {
 for (const change of [h => { h.page.pageVisible = false }, h => h.setAccount('other'), h => { h.page.session.team = { avatar: 'event' } }]) {
  const h = chat(), job = h.page.refreshTeamAvatar(); change(h); const before = h.page.session.team
  h.pending.resolve({ avatar: 'stale' }); await job; assert.equal(h.page.session.team, before)
 }
})
test('cloud conversations use the matching SDK batch API and discard a detached response', async () => {
 const h = conversation(); h.core.localConversation = false
 h.core.sdk.localConversationService = { getConversationListByIds: () => { throw Error('wrong API') } }
 const row = { conversation: { conversationId: 'g', type: 3, avatar: 'old' } }; h.page.items = [row]
 const job = h.page.refreshTeamAvatars(); h.page.attached = false; h.page.generation++
 h.pending.shift().resolve([{ conversationId: 'g', type: 3, avatar: 'new' }]); await job
 assert.equal(row.conversation.avatar, 'old')
})
function avatarPage() {
 const calls = []
 const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
 const start = source.indexOf('  private hidePage(): void')
 assert.ok(start >= 0)
 const method = source.slice(start, source.indexOf('  @Monitor', start))
 const globals = { exports: {}, calls, OsWindowSurface: { shared: { hide: () => calls.push('surface-hide') } } }
 const fields = `avatarPickerOpen=false;activePage=true;showAvatar=true;avatarEditing=true;showMenu=true;kind='info';ownerGeneration=0;groupInfoGeneration=0;surfaceId=1;avatarPreview='photo://draft';avatarPreviewUrl='https://old';
  state={resetCreateTeamDraft:()=>calls.push('reset')};conversationSettings={detach:()=>calls.push('settings-detach')};rules={detach:()=>calls.push('rules-detach')};`

 vm.runInNewContext(ts.transpileModule(`export class Page { ${fields} ${method} }`, {compilerOptions:{module:1,target:9}}).outputText, globals)
 return { page: new globals.exports.Page(), calls }
}
test('system avatar picker coverage preserves the draft and editor until its result returns', () => {
 const h = avatarPage(); h.page.avatarPickerOpen = true; h.page.hidePage()
 assert.equal(h.page.showAvatar, true); assert.equal(h.page.avatarEditing, true)
 assert.equal(h.page.activePage, true); assert.deepEqual(h.calls, [])
})
test('leaving the real group destination clears its avatar draft and page lifetimes', () => {
 const h = avatarPage(); h.page.hidePage()
 assert.equal(h.page.showAvatar, false); assert.equal(h.page.activePage, false)
 assert.equal(h.page.avatarEditing, false); assert.equal(h.page.avatarPreview, ''); assert.equal(h.page.avatarPreviewUrl, '')
 assert.equal(h.calls.includes('settings-detach'), true)
})
function backPage() {
 const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
 const start = source.indexOf('  private back(): void'); assert.ok(start >= 0)
 const method = source.slice(start, source.indexOf('  @Monitor', start)), globals = { exports: {} }
 const fields = `showAvatar=true;showMenu=false;selectedMode=false;avatarEditing=true;avatarPreview='photo://draft';avatarPreviewUrl='https://old';pathStack={pop:()=>{}};`
 vm.runInNewContext(ts.transpileModule(`export class Page { ${fields} ${method} }`, { compilerOptions: { module: 1, target: 9 } }).outputText, globals)
 return new globals.exports.Page()
}
test('closing the avatar editor on the group destination restores the saved avatar', () => {
 const page = backPage(); page.back()
 assert.equal(page.showAvatar, false); assert.equal(page.avatarEditing, false)
 assert.equal(page.avatarPreview, ''); assert.equal(page.avatarPreviewUrl, '')
})
