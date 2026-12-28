const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')
const { compile, osPersonSearch, osDisplayName, compareTeamMembers, personSearchMethod } = require('./person-search-harness.cjs')
const root = path.join(__dirname, '../src/main/ets')
const team = fs.readFileSync(path.join(root, 'pages/TeamPages.ets'), 'utf8')
const roles = { V2NIM_TEAM_MEMBER_ROLE_OWNER: 1, V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2, V2NIM_TEAM_MEMBER_ROLE_NORMAL: 0 }
function state() {
  const user = { accountId: 'raw-id', name: 'Remote Name' }
  const friend = { accountId: user.accountId, alias: 'Saved Buddy', userProfile: user }
  const member = { accountId: user.accountId, teamId: 'g', teamNick: 'Room Nick', inTeam: true, memberRole: 0 }
  return {
    userObject: user, friendObject: friend, memberObject: member,
    currentAccountId: 'self', friends: [friend], members: [member], teams: [],
    user: id => id === user.accountId ? user : undefined, friend: id => id === friend.accountId ? friend : undefined,
    member: (teamId, id) => teamId === member.teamId && id === member.accountId ? member : undefined,
    name(id, teamId = '') { return osDisplayName(id, this.user(id), this.friend(id), teamId ? this.member(teamId, id) : undefined, id === this.currentAccountId) },
    avatarName: () => user.name, avatar: () => '',
    sortedFriends(query) { assert.equal(query, '', 'a narrow display-name query must not prefilter alternate identities'); return this.friends }
  }
}
function page(currentState = state()) {
  const refresh = team.slice(team.indexOf('  refreshLists()'), team.indexOf('  private listsPage()'))
  const { Page } = compile(`export class Page { state=currentState; query=''; teamId='g'; kind='members'; ui={language:'en'};
    indexLanguage='en';indexStrategy={project:items=>({rows:items.map(item=>({item}))})};
    members={replace:rows=>{this.memberRows=rows}};friends={replace:rows=>{this.friendRows=rows}};groups={replace:()=>{}};
    listsPage(){return true}; ${personSearchMethod(team)} ${refresh} }`, {
    currentState, osPersonSearch, compareTeamMembers, osJoinedTeams: () => [], V2NIMTeamMemberRole: roles
  })
  return new Page()
}
test('real group filter matches alias, group nickname, profile name and account ID without replacing SDK references', () => {
  const p = page()
  for (const query of ['Saved', 'Room', 'Remote', 'raw-id']) {
    p.query = query; p.refreshLists()
    assert.equal(p.memberCount, 1, query)
    assert.equal(p.memberRows[0], p.state.memberObject)
    assert.equal(p.personSearch('raw-id', p.state.memberObject).primaryText, 'Saved Buddy')
  }
  p.query = 'unmatched'; p.refreshLists(); assert.equal(p.memberCount, 0)
})
test('real invitation filter can find a profile name hidden by an alias and keeps existing-member exclusion', () => {
  const p = page(); p.query = 'Remote'; p.refreshLists(); assert.equal(p.friendCount, 0)
  p.state.members = []; p.refreshLists(); assert.equal(p.friendRows[0].item, p.state.friendObject)
})
function renderHelpers(currentState, query) {
  const names = []
  const style = new Proxy({}, { get: () => () => style })
  const element = () => style
  return { names, style, globals: {
    currentState, osPersonSearch, ContactState: { shared: currentState }, OsUiState: { shared: { direction: 0 } },
    Style: style, Row: element, Column: element, Stack: element, Text: element, Divider: element, OsAvatar: element, OsIcon: element,
    OsSearchName: props => { names.push(props); return style }, $r: key => key, LengthMetrics: { vp: n => n },
    Direction: { Rtl: 1 }, Color: { Transparent: 0 }, TextAlign: { Start: 0 }, TextOverflow: { Ellipsis: 0 }, HorizontalAlign: { Start: 0 },
    V2NIMTeamMemberRole: roles, ContactActionPill: element
  } }
}
function declarative(source) {
  return source.replace(/@Builder\s+/g, '').replace(/\b(Column|Row|Stack|Text)\(([^)]*)\)\s*\{/g, '$1($2); {').replace(/\}\s*\./g, '}; Style.')
}
test('actual group member row shows the stable alias and the matching hidden field', () => {
  const s = state(), h = renderHelpers(s)
  const start = team.indexOf('  @Builder private memberRow(')
  const body = declarative(team.slice(start, team.indexOf('  @Builder private pageList()', start)))
  const { Page } = compile(`export class Page { state=currentState;teamId='g';kind='members';ui={direction:0};query='Remote';
    role(){return ''}; ${personSearchMethod(team)} ${body} }`, h.globals)
  const p = new Page(); p.memberRow(s.memberObject)
  assert.equal(h.names[0].name, 'Saved Buddy')
  assert.equal(h.names[0].secondaryText, 'Remote Name')
  p.query = 'Saved'; p.memberRow(s.memberObject)
  assert.equal(h.names[1].secondaryText, '')
})
test('actual invitation choice row uses the same hidden-name projection as its filter', () => {
  const s = state(), h = renderHelpers(s)
  const widgets = fs.readFileSync(path.join(root, 'view/TeamWidgets.ets'), 'utf8')
  const body = declarative(widgets.slice(widgets.indexOf('export struct TeamChoiceRow')).replace('export struct', 'export class')
    .replace(/@(?:Param|Event|Local)\s+/g, ''))
  const { TeamChoiceRow } = compile(body, h.globals)
  const row = new TeamChoiceRow(); row.accountId = 'raw-id'; row.query = 'Remote'; row.build()
  assert.equal(h.names[0].name, 'Saved Buddy')
  assert.equal(h.names[0].secondaryText, 'Remote Name')
  row.query = ''; row.build(); assert.equal(h.names[1].secondaryText, '')
})
test('actual Contacts refresh finds a hidden profile name while preserving the alias used for sorting', () => {
  const contacts = fs.readFileSync(path.join(root, 'pages/ContactPages.ets'), 'utf8')
  const start = contacts.indexOf('  refreshFriends()')
  const body = contacts.slice(start, contacts.indexOf('  @Monitor', start))
  const s = state(), projectedNames = []
  const { Page } = compile(`export class Page { state=currentState;query='Remote';ui={language:'en'};indexLanguage='en';
    indexStrategy={project:(items,name)=>{items.forEach(item=>projectedNames.push(name(item)));return {rows:items.map(item=>({item})),rail:[],diagnostics:[]}}};
    friends={replace:rows=>{this.rows=rows}}; ${body} }`, { currentState: s, osPersonSearch, projectedNames })
  const p = new Page(); p.refreshFriends()
  assert.equal(p.rows[0].item, s.friendObject)
  assert.deepEqual(projectedNames, ['Saved Buddy'])
})

test('members-first creation searches hidden profile names, retains SDK friend references, and excludes self',()=>{
 const src=fs.readFileSync(path.join(root,'pages/CreateTeamPage.ets'),'utf8');const start=src.indexOf('  refreshFriends():');const method=src.slice(start,src.indexOf('  private toggle(',start));const s=state();s.friends.push({accountId:'self',userProfile:{name:'Remote Self'}})
 const {Page}=compile(`export class Page {state=currentState;query='Remote';ui={language:'en'};indexLanguage='en';indexStrategy={project:items=>({rows:items.map(item=>({item}))})};friends={replace:rows=>{this.rows=rows}};${method}}`,{currentState:s,osPersonSearch})
 const p=new Page();p.refreshFriends();assert.equal(p.friendCount,1);assert.equal(p.rows[0].item,s.friendObject)
})
