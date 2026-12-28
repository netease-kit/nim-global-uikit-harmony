const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { load } = require('./person-search-harness.cjs')

// Execute the real list and row builders as a UI projection. A mounted row keeps its
// initial arguments, as ArkUI ForEach does for an unchanged key. This does not model
// ArkUI dependency tracking; device validation remains necessary for that behavior.
function fixture() {
  let source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/ForwardSelectPage.ets'), 'utf8')
  source = source.slice(source.indexOf('@ComponentV2'), source.indexOf('  @Builder private footer()')) + '\n}'
  source = source.replace('@ComponentV2', '').replace('export struct', 'export class')
    .replace(/@(?:Local|Computed|Builder)\s*/g, '')
    .replace(/\b(Column|Row|Stack|List|ListItem)\(([^)]*)\)\s*\{/g, '$1($2); {')
    .replace(/\}\s*\./g, '}; Style.')
  const state = { accountId: 'self', friends: [], conversations: [] }
  const names = [], avatars = [], rowIds = [], clicks = []
  const style = new Proxy({}, { get: (_, name) => (...args) => {
    if (name === 'id') rowIds.push(args[0])
    if (name === 'onClick') clicks.push(args[0])
    return style
  } })
  const element = () => style
  const context = { exports: {}, Curve: { EaseOut: 0 }, ...load('OsIdentity'), ...load('OsPersonSearch'), state,
    MessageState: { shared: state }, OsUiState: { shared: { direction: 0 } }, ChatSession: class {}, NavPathStack: class {}, TabsController: class {},
    ChatCore: { sdk: { conversationIdUtil: { p2pConversationId: id => 'self|1|' + id } } },
    ForwardMode: { NewChat: 'new_chat' }, ...presentation(), Style: style,
    Row: element, Stack: element, Column: element, List: element, ListItem: element, Text: element, OsIcon: element, OsEmpty: element,
    OsSearchName: props => { names.push(props); return style }, OsAvatar: props => { avatars.push(props); return style },
    ForEach: (items, builder) => items.forEach(builder), $r: key => key, LengthMetrics: { vp: value => value },
    Color: { Transparent: 0 }, TextAlign: { Start: 0 }, FlexAlign: { Center: 0 }, BarState: { Off: 0 } }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const picker = new context.exports.ForwardSelectPage()
  picker.getUIContext = () => ({ animateTo: (_options, action) => action(), getFocusController: () => ({ clearFocus() {} }) })
  function mount(id, friend) {
    const renderRow = picker.targetRow, calls = []
    picker.targetRow = (...args) => calls.push(args)
    try { picker.targets(friend ? 1 : 0) } finally { picker.targetRow = renderRow }
    const args = calls.find(args => args[0] === id && (typeof args[1] === 'boolean' ? args[1] : args[3]) === friend)
    assert.ok(args, `the real list must mount ${id}`)
    assert.equal(args.length, 2, 'mounted rows must capture only their stable ID and target kind')
    return () => {
      names.length = 0; avatars.length = 0; rowIds.length = 0; clicks.length = 0
      renderRow.apply(picker, args)
      assert.equal(rowIds[0], `forward-target-${friend ? 'friend' : 'conversation'}-${id}`)
      return { name: names[0], avatar: avatars[0], click: clicks[0] }
    }
  }
  return { picker, state, mount }
}
function presentation() {
  const context = { exports: {} }
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ForwardPresentation.ts'), 'utf8')
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  return context.exports
}

test('same mounted friend row emits the current hidden ID after empty query and clears it for the primary name', () => {
  const { picker, state, mount } = fixture()
  const friend = { accountId: '391609665634560', userProfile: { name: '170', avatar: 'original' } }
  state.friends = [friend]
  const render = mount(friend.accountId, true)
  assert.equal(render().name.secondaryText, '')
  picker.query = '3916'
  const matched = render()
  assert.equal(matched.name.name, '170')
  assert.equal(matched.name.query, '3916')
  assert.equal(matched.name.secondaryText, friend.accountId)
  picker.query = '170'; assert.equal(render().name.secondaryText, '')
  picker.query = ''; assert.equal(render().name.secondaryText, '')
})

test('mounted friend row reads replacement SDK remarks and avatar while preserving profile-name initials', () => {
  const { picker, state, mount } = fixture()
  const friend = { accountId: 'friend-id', alias: 'Original', userProfile: { name: 'Profile Old', avatar: 'old' } }
  state.friends = [friend]
  const render = mount(friend.accountId, true)
  assert.equal(render().name.name, 'Original')
  const latest = { accountId: friend.accountId, alias: 'Latest Remark', userProfile: { name: 'Latest Profile', avatar: 'new' } }
  state.friends = [latest]; picker.query = 'profile'
  const row = render()
  assert.equal(row.name.name, 'Latest Remark')
  assert.equal(row.name.secondaryText, 'Latest Profile')
  assert.equal(row.avatar.name, 'Latest Profile')
  assert.equal(row.avatar.avatar, 'new')
  assert.equal(picker.friendById.get(friend.accountId), latest)
  latest.alias = 'Updated Remark'; latest.userProfile = { name: 'Updated Profile', avatar: 'updated' }
  assert.equal(render().name.name, 'Updated Remark')
  assert.equal(render().avatar.avatar, 'updated')
})

test('a removed friend row safely falls back to its stable ID without showing stale identity', () => {
  const { state, mount } = fixture()
  state.friends = [{ accountId: 'friend-id', alias: 'Removed', userProfile: { name: 'Removed Profile', avatar: 'removed' } }]
  const render = mount('friend-id', true)
  state.friends = []
  const row = render()
  assert.equal(row.name.name, 'friend-id')
  assert.equal(row.name.secondaryText, '')
  assert.equal(row.avatar.name, 'friend-id')
  assert.equal(row.avatar.avatar, '')
})

test('recent rows read the current conversation object and retain only their existing name search', () => {
  const { picker, state, mount } = fixture()
  state.conversations = [{ conversationId: 'conversation-id', name: 'Recent Name', avatar: 'old' }]
  state.friends = [{ accountId: 'conversation-id', alias: 'Hidden Alias', userProfile: { name: 'Profile' } }]
  const render = mount('conversation-id', false)
  const latest = { conversationId: 'conversation-id', name: 'Updated Recent', avatar: 'new' }
  state.conversations = [latest]; picker.query = 'recent'
  const row = render()
  assert.equal(row.name.name, latest.name); assert.equal(row.name.secondaryText, '')
  assert.equal(row.avatar.name, latest.name); assert.equal(row.avatar.avatar, latest.avatar)
  assert.equal(picker.conversationById.get(latest.conversationId), latest)
  picker.query = 'Hidden Alias'; assert.equal(picker.conversations().length, 0)
  picker.query = 'conversation-id'; assert.equal(picker.conversations().length, 0)
  state.conversations = []; assert.equal(render().name.name, 'conversation-id')
  assert.equal(render().avatar.avatar, '')
})

test('the same row click still selects, cancels, and ignores taps during submission', () => {
  const { picker, state, mount } = fixture()
  state.friends = [{ accountId: 'friend-id', userProfile: { name: 'Profile' } }]
  const render = mount('friend-id', true)
  render().click(); assert.equal(picker.selected[0].id, 'friend-id'); assert.equal(picker.selected[0].friend, true)
  render().click(); assert.equal(picker.selected.length, 0)
  picker.submitting = true; render().click(); assert.equal(picker.selected.length, 0)
})

test('sheet back returns from selected management before dismissing the whole picker', () => {
  const { picker } = fixture()
  const transitions = []
  picker.selectionPages = { changeIndex: index => transitions.push(index) }
  let dismissals = 0
  const action = { dismiss: () => dismissals++ }
  picker.showSelected(true)
  picker.dismissSheet(action)
  assert.equal(picker.selectedPage, false)
  assert.deepEqual(transitions, [1, 0])
  assert.equal(dismissals, 0)
  picker.dismissSheet(action)
  assert.equal(dismissals, 1)
})
