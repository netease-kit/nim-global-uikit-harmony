const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { osPersonSearch, compareTeamMembers, personSearchMethod } = require('./person-search-harness.cjs')
function compile(source, globals = {}) {
  const context = { exports: {}, ...globals }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  return context.exports
}
function page() {
  const root = path.join(__dirname, '../src/main/ets')
  const rows = compile(fs.readFileSync(path.join(root, 'view/ContactSectionRows.ets'), 'utf8'))
  const index = compile(fs.readFileSync(path.join(root, 'view/ContactIndex.ets'), 'utf8'), { require: () => rows })
  const strategy = locale => new index.ContactIndexStrategy(locale, {
    diagnostics: [], arabicLabels: ['ا', 'م'], hanAvailable: true, latinAvailable: true,
    normalize: value => value.normalize('NFC'), isLetter: value => /^\p{L}/u.test(value), isHan: value => /^\p{Script=Han}/u.test(value),
    latinKey: value => value.replace('张三', 'zhang san').normalize('NFD').replace(/\p{M}/gu, ''),
    arabicSection: value => value.startsWith('م') ? 'م' : 'ا',
    compare: (locale, variant, left, right) => left.localeCompare(right, locale, { numeric: true, sensitivity: variant ? 'variant' : 'base' })
  })
  const source = fs.readFileSync(path.join(root, 'pages/TeamPages.ets'), 'utf8')
  const refresh = source.slice(source.indexOf('  refreshLists()'), source.indexOf('  private listsPage()'))
  const legacyStart = source.indexOf('  private section(')
  const legacy = legacyStart < 0 ? '' : source.slice(legacyStart, source.indexOf('  @Builder private letterHeader(', legacyStart))
  const names = new Map([['han', '张三'], ['accent', 'Élodie'], ['arabic', 'محمد'], ['latin', 'Alice']])
  const members = Array.from(names.keys(), accountId => ({ accountId, teamId: 'g', inTeam: true, memberRole: 0 }))
  members.push({ accountId: 'gone', teamId: 'g', inTeam: false }, { accountId: 'elsewhere', teamId: 'other', inTeam: true })
  const { Page } = compile(`export class Page { kind='members'; teamId='g'; query=''; ui={language:'en'};
    state={members,teams:[],currentAccountId:'self',member:()=>undefined,name:id=>names.get(id)??id,
      user:id=>({accountId:id,name:names.get(id)??id}),friend:()=>undefined,sortedFriends:()=>[{accountId:'latin'},{accountId:'new'}]};
    friends={replace:value=>{this.friendRows=value}}; members={replace:value=>{this.memberRows=value}}; groups={replace:()=>{}};
    listsPage(){return true} ${personSearchMethod(source)} ${refresh} ${legacy} }`, {
      ...rows, members, names, osPersonSearch, createContactIndexStrategy: strategy, compareTeamMembers, osJoinedTeams: () => [],
      V2NIMTeamMemberRole: { V2NIM_TEAM_MEMBER_ROLE_OWNER: 1, V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2, V2NIM_TEAM_MEMBER_ROLE_NORMAL: 0 }
    })
  return { page: new Page(), original: members }
}
test('group members preserve SDK order for equal role/join time across languages, without name sections', () => {
  const h = page(); h.page.refreshLists()
  assert.deepEqual(Array.from(h.page.memberRows, row => row.accountId), ['han', 'accent', 'arabic', 'latin'])
  h.page.memberRows.forEach(row => assert.equal(row, h.original.find(member => member.accountId === row.accountId)))
  h.page.ui.language = 'ar'; h.page.refreshLists()
  assert.deepEqual(Array.from(h.page.memberRows, row => row.accountId), ['han', 'accent', 'arabic', 'latin'])
})
test('group member search keeps the visible alias and excludes departed and other-group members', () => {
  const h = page(); h.page.query = 'Élo'; h.page.refreshLists()
  assert.deepEqual(Array.from(h.page.memberRows, row => row.accountId), ['accent'])
  assert.equal(h.page.memberCount, 1)
  h.page.query = 'han'; h.page.refreshLists()
  assert.equal(h.page.memberRows[0], h.original.find(member => member.accountId === 'han'))
})
