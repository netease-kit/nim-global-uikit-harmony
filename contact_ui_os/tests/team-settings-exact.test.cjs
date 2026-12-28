const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
function method(name) {
  const start = source.indexOf(`  @Builder private ${name}(`)
  if (start < 0) return ''
  const open = source.indexOf('{', source.indexOf(') {', start)), next = source.indexOf('\n  @Builder ', open)
  return source.slice(start, next < 0 ? source.length : next)
}
// Execute real declarative branches and event callbacks; neutralize only container syntax and styling.
function harness({ owner = true, manages = owner, discussion = false } = {}) {
  const rows = [], sections = [], shared = [], controls = [], bindings = [], navigations = [], labels = [], clicks = []
  const style = new Proxy({}, { get: (_target, name) => (...args) => {
    if (name === 'bindMenu') bindings.push(args)
    if (name === 'onClick') clicks.push(args[0])
    return style
  } })
  const element = () => style
  const body = (method('groupInfo') + method('menuAction') + method('infoMenu') + method('menuHeader'))
    .replace(/@Builder\s+/g, '').replace(/\b(Column|Row|Stack|Button)\(([^)]*)\)\s*\{/g, '$1($2); {')
    .replace(/\}\s*\./g, '}; Style.')
  const context = { exports: {}, Style: style, Column: element, Row: element, Stack: element,
    TeamSetting: props => { rows.push(props); return style }, TeamRuleSwitch: props => { rows.push(props); return style }, TeamSection: props => { sections.push(props.title); return style },
    ContactSharedContent: props => { shared.push(props); return style }, TeamMemberStrip: element, TeamProfileIdentity: element, TeamIntro: element,
    OsIcon: element, Text: text => { labels.push(text); return style }, Button: element, Blank: element,
    OsGlassButton: props => { controls.push(props); return style },
    $r: key => key, LengthMetrics: { vp: n => n }, Direction: { Rtl: 1 }, Placement: { BottomLeft: 1, BottomRight: 2 },
    TextAlign: { Start: 0, Center: 1 }, TextOverflow: { Ellipsis: 0 }, FontWeight: { Medium: 500 }, HitTestMode: { None: 0 },
    Color: { Transparent: 0 }, ButtonType: { Normal: 0 },
    V2NIMTeamMessageMuteMode: { V2NIM_TEAM_MESSAGE_MUTE_MODE_OFF: 0 }, V2NIMTeamChatBannedMode: { V2NIM_TEAM_CHAT_BANNED_MODE_UNBAN: 0 },
    V2NIMTeamInviteMode: { V2NIM_TEAM_INVITE_MODE_ALL: 0, V2NIM_TEAM_INVITE_MODE_MANAGER: 1 }, V2NIMTeamUpdateInfoMode: { V2NIM_TEAM_UPDATE_INFO_MODE_ALL: 0, V2NIM_TEAM_UPDATE_INFO_MODE_MANAGER: 1 },
    V2NIMTeamAgreeMode: { V2NIM_TEAM_AGREE_MODE_AUTH: 0, V2NIM_TEAM_AGREE_MODE_NO_AUTH: 1 },
    RouteNames: { GROUP_EDIT: 'edit', GROUP_MEMBERS: 'members', GROUP_MEMBER: 'member' },
    ContactRouteParams: class {},
  }
  const program = `export class Page { kind='info'; teamId='g'; ui={direction:0}; backTitle='Chat'; showMenu=false; activePage=true;
    state={team:()=>({chatBannedMode:0}), member:()=>({}), currentAccountId:'self', manages:()=>${manages},
      owner:()=>${owner},canLeaveTeam:()=>true,edits:()=>${manages},invites:()=>true};
    rules={value:(_field,value)=>value};
    conversationSettings={muteMode:0,conversation:{stickTop:false},pinned:false,notifications:true,busy:false};
    isDiscussion(){return ${discussion}};conversationId(){return 'native:g'};open(...args){navigations.push(args)};
    back(){if(this.showMenu){this.showMenu=false}else{navigations.push(['back'])}};
    ${body} }`
  context.navigations = navigations
  vm.runInNewContext(ts.transpileModule(program, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  return { page: new context.exports.Page(), rows, sections, shared, controls, bindings, navigations, labels, clicks }
}
const titles = h => h.rows.map(row => row.title.replace('app.string.', ''))
test('owner group info renders exactly the latest settings capabilities', () => {
  const h = harness(); h.page.groupInfo()
  assert.deepEqual(titles(h), ['os_team_mark', 'os_team_history',
    'os_my_group_nick', 'os_mute_group', 'os_manager', 'os_invite_permission', 'os_edit_permission', 'os_invitation_approval',
    'os_join_needs_approval', 'os_dismiss_group'])
  assert.equal(h.shared.length, 0)
})
test('ordinary members cannot reach management actions and see the native leave action', () => {
  const h = harness({ owner: false }); h.page.groupInfo()
  assert.deepEqual(titles(h), ['os_team_mark', 'os_team_history', 'os_my_group_nick', 'os_leave_group'])
})
test('discussion info keeps its compact permissions and native leave semantics', () => {
  const h = harness({ discussion: true }); h.page.groupInfo()
  assert.deepEqual(titles(h), ['os_team_mark', 'os_team_history', 'os_leave_discussion'])
})
test('the actual more button binds the native menu and outside dismissal resets its controlled state', () => {
  const h = harness()
  assert.equal(typeof h.page.menuHeader, 'function')
  h.page.menuHeader('Chat', false)
  assert.ok(!h.labels.includes('Chat'), 'the latest group card starts with an untitled back control; scrolled identity is separate')
  const more = h.controls.find(control => control.label === 'app.string.os_more')
  assert.ok(more); more.onPress(); assert.equal(h.page.showMenu, true)
  assert.equal(h.bindings.length, 1)
  const options = h.bindings[0][2]
  assert.equal(options.placement, 2)
  options.onDisappear(); assert.equal(h.page.showMenu, false)
  more.onPress(); h.page.back(); assert.equal(h.page.showMenu, false)
  assert.equal(h.navigations.length, 0)
})
test('RTL menu anchors below logical end, while missing edit permissions remove its trigger', () => {
  const h = harness(); h.page.ui.direction = 1; h.page.menuHeader('Chat', false)
  assert.equal(h.bindings[0][2].placement, 1)
  const ordinary = harness({ owner: false }); ordinary.page.menuHeader('Chat', false)
  assert.equal(ordinary.bindings.length, 0)
  assert.equal(ordinary.controls.some(control => control.label === 'app.string.os_more'), false)
})
test('group info menu edits only name and description and closes before navigating', () => {
  const h = harness(); h.page.showMenu = true; h.page.infoMenu()
  assert.deepEqual(h.labels, ['app.string.os_group_edit_name', 'app.string.os_group_edit_description'])
  assert.equal(h.clicks.length, 2)
  h.clicks[1](); assert.equal(h.page.showMenu, false)
  assert.deepEqual(Array.from(h.navigations[0]), ['edit', 'intro'])
})

test('SDK角色迟到后头部重新读取真实权限，不使用创建时捕获的false', () => {
  const h = harness({ owner: false })
  h.page.menuHeader('Chat', false)
  assert.equal(h.controls.some(control => control.label === 'app.string.os_more'), false)
  h.page.state.edits = () => true
  // 模拟已有Builder参数不变；权限必须由头部自身读取可观察状态。
  h.page.menuHeader('Chat', false)
  assert.equal(h.controls.some(control => control.label === 'app.string.os_more'), true)
})
