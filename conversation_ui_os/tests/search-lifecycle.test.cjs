const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ConversationSearchView.ets'), 'utf8')
function method(name) {
  const match = new RegExp(`  (?:private )?${name}\\(`).exec(source)
  if (!match) return ''
  const start = match.index
  let end = source.indexOf('{', start) + 1, depth = 1
  while (depth) { if (source[end] === '{') depth++; if (source[end] === '}') depth--; end++ }
  return source.slice(start, end).replace('private ', '')
}
function page() {
  const timers = new Map(), events = []
  let id = 0
  const context = { exports: {}, setTimeout: callback => { timers.set(++id, callback); return id }, clearTimeout: key => timers.delete(key) }
  const code = 'class Search { focusTimer = -1; ' + ['aboutToAppear', 'aboutToDisappear', 'cancelFocus', 'leave', 'openContact', 'openTeam'].map(method).join('\n') + ' }; exports.Search = Search'
  vm.runInNewContext(ts.transpileModule(code, { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  const search = new context.exports.Search()
  search.getUIContext = () => ({ getFocusController: () => ({ requestFocus: () => events.push('focus'), clearFocus: () => events.push('clear') }) })
  search.onRemember = () => events.push('remember')
  search.onContact = () => events.push('contact')
  search.onTeam = () => events.push('team')
  search.onBack = () => events.push('back')
  return { search, events, flush: () => { for (const callback of [...timers.values()]) callback(); timers.clear() } }
}
for (const [method, item, event] of [['openContact', { accountId: 'a' }, 'contact'], ['openTeam', { teamId: 't' }, 'team']]) {
  test(`pending entry focus never steals keyboard from the ${event} destination`, () => {
    const p = page(); p.search.aboutToAppear(); p.search[method](item); p.flush()
    assert.ok(p.events.includes(event))
    assert.ok(!p.events.includes('focus'), 'a delayed search focus must not execute behind the new page')
  })
}
test('unmount cancels pending focus while a visible search focuses once', () => {
  const p = page(); p.search.aboutToAppear(); p.search.aboutToDisappear(); p.flush()
  assert.deepEqual(p.events, [])
  const active = page(); active.search.aboutToAppear(); active.flush(); active.flush()
  assert.deepEqual(active.events, ['focus'])
})
