const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { osPersonSearch, compareTeamMembers, personSearchMethod } = require('./person-search-harness.cjs')
const root = path.join(__dirname, '../src/main/ets')
function compile(body, globals = {}) {
  const context = { exports: {}, ...globals }
  const undecorated = body.replace(/@Monitor\([^)]*\)\s*/g, '')
  vm.runInNewContext(ts.transpileModule(undecorated, { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  return context.exports
}
const source = name => fs.readFileSync(path.join(root, name), 'utf8')
const { ContactDataSource } = compile(source('state/ContactDataSource.ets'))
function helpers() {
  const file = path.join(root, 'view/ContactSectionRows.ets')
  return fs.existsSync(file) ? compile(fs.readFileSync(file, 'utf8')) : {}
}
// These lifecycle cases use ASCII fixtures; the real strategy is exercised with a native-free adapter.
const { ContactIndexStrategy } = compile(source('view/ContactIndex.ets'), { require: () => helpers() })
const createContactIndexStrategy = locale => new ContactIndexStrategy(locale, {
  diagnostics: [], arabicLabels: [], hanAvailable: true, latinAvailable: true,
  normalize: text => text, isLetter: text => /^[A-Za-z]$/.test(text), isHan: () => false,
  latinKey: text => text, arabicSection: () => '', compare: (_locale, _variant, a, b) => a < b ? -1 : a > b ? 1 : 0
})
function harness(kind) {
  const contacts = kind === 'contacts'
  const src = source(contacts ? 'pages/ContactPages.ets' : 'pages/TeamPages.ets')
  const data = kind === 'members' ? 'members' : 'friends'
  const start = src.indexOf(`LazyForEach(this.${data}, (`)
  const callback = src.slice(start).match(/^LazyForEach\(this\.\w+, \(([^)]*)\) => \{/)[1]
  const condition = kind === 'members' ? 'false' : src.slice(start).match(/if \((.*?)\) \{/)[1]
  const methods = contacts
    ? src.slice(src.indexOf('  refreshFriends()'), src.indexOf('  @Builder private entry('))
    : personSearchMethod(src) + src.slice(src.indexOf('  refreshLists()'), src.indexOf('  private listsPage()'))
  const { Page } = compile(`export class Page { state; query=''; teamId='g'; kind='members'; ui={language:'en'};
    friends=new ContactDataSource(); members=new ContactDataSource(); groups=new ContactDataSource();
    listsPage(){return true}; alphabet=[];scroller={scrollToIndex:(...args)=>this.scroll=args}; ${methods}
    renderHeader(${callback}) { return ${condition} } }`, { ContactDataSource, ...helpers(), osPersonSearch, createContactIndexStrategy, ScrollAlign: { START: 'start' },
    compareTeamMembers, osJoinedTeams: () => [], V2NIMTeamMemberRole: { V2NIM_TEAM_MEMBER_ROLE_OWNER: 1, V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2, V2NIM_TEAM_MEMBER_ROLE_NORMAL: 0 } })
  const p = new Page()
  const items = ['a', 'b', 'c'].map(accountId => ({ accountId, teamId: 'g', inTeam: true, memberRole: 0 }))
  let current = items
  p.state = { currentAccountId: 'self', member: () => undefined, teams: [], user: id => ({ accountId: id, name: id.toUpperCase() }), friend: () => undefined,
    get members() { return kind === 'members' ? current : [] },
    get friends() { return current }, sortedFriends: () => current, name: id => id.toUpperCase() }
  const refresh = () => contacts ? p.refreshFriends() : p.refreshLists()
  refresh()
  return { p, items, data: p[data], refresh, replace: rows => { current = rows; refresh() } }
}
for (const kind of ['contacts', 'friends', 'members']) {
  for (const update of ['clear', 'shrink']) {
    test(`${kind}: retained old LazyForEach row keeps its header after source ${update}`, () => {
      const h = harness(kind), oldRow = h.data.getData(2)
      assert.equal(h.p.renderHeader(oldRow, 2), kind !== 'members')
      h.replace(update === 'clear' ? [] : [h.items[0]])
      assert.equal(h.data.totalCount(), update === 'clear' ? 0 : 1)
      assert.doesNotThrow(() => assert.equal(h.p.renderHeader(oldRow, 2), kind !== 'members'))
      assert.equal(oldRow.item ?? oldRow, h.items[2], 'the lazy row retains the original SDK object')
    })
  }
}
test('contact letter index keeps the four fixed entries and current filtered row positions', () => {
  const h = harness('contacts')
  h.replace([h.items[1], h.items[2]])
  h.p.jump('C')
  assert.deepEqual(Array.from(h.p.scroll), [5, false, 'start'])
})

test('section rows keep sorted SDK references and duplicate-name boundaries from their own generation', () => {
  const { contactSectionRows } = helpers()
  const sdk = [{ accountId: 'a1' }, { accountId: 'a2' }, { accountId: 'b' }, { accountId: 'other' }]
  const names = new Map([['a1', 'A'], ['a2', 'A'], ['b', 'B'], ['other', '#']])
  const rows = contactSectionRows(sdk, item => names.get(item.accountId))
  assert.deepEqual(Array.from(rows, row => row.startsSection), [true, false, true, true])
  assert.deepEqual(Array.from(rows, row => row.section), ['A', 'A', 'B', '#'])
  rows.forEach((row, index) => assert.equal(row.item, sdk[index]))
  const old = rows[1]
  const filtered = contactSectionRows([sdk[1]], () => 'Z')
  assert.equal(filtered[0].startsSection, true)
  assert.equal(filtered[0].section, 'Z')
  assert.equal(old.startsSection, false)
  assert.equal(old.section, 'A')
})

test('filtered contacts hide all fixed entries and the letter rail jumps directly to the filtered person', () => {
 const h=harness('contacts');h.p.query='c';h.refresh();h.p.jump('C')
 assert.deepEqual(Array.from(h.p.scroll),[0,false,'start'])
})
