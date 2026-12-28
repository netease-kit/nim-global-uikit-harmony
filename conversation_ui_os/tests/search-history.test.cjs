const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const view = path.join(__dirname, '../src/main/ets/view')
function load(file, dependencies) {
  const context = { exports: {}, require: name => dependencies[name], console }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(view, file), 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  return context.exports
}
function fixture() {
  const data = new Map(), store = { getSync: (key, fallback) => data.get(key) ?? fallback,
    putSync: (key, value) => data.set(key, value), flush: () => Promise.resolve() }
  const presentation = load('ConversationPresentation.ets', { '@nimsdk/base': {}, '@nimkit-overseas/chat_core_os': {} })
  const { ConversationSearchHistory } = load('ConversationSearchHistory.ets', {
    '@kit.ArkData': { preferences: { getPreferencesSync: () => store } },
    './ConversationPresentation': presentation
  })
  return { data, History: ConversationSearchHistory }
}
test('recent keywords persist per app/account, rotate at ten and deduplicate without touching SDK data', () => {
  const { History } = fixture(), h = new History()
  h.restore({}, 'app', 'a')
  for (let i=1; i<=11; i++) h.remember(`term${i}`)
  assert.deepEqual(Array.from(h.terms), ['term11','term10','term9','term8','term7','term6','term5','term4','term3','term2'])
  h.remember(' TERM8 ')
  assert.equal(h.terms[0], 'TERM8'); assert.equal(h.terms.length, 10)
  const restored = new History(); restored.restore({}, 'app', 'a')
  assert.deepEqual(Array.from(restored.terms), Array.from(h.terms))
  restored.remove('TERM8'); assert.equal(restored.terms.length, 9)
  h.restore({}, 'app', 'b'); assert.deepEqual(Array.from(h.terms), [])
  h.restore({}, 'other-app', 'a'); assert.deepEqual(Array.from(h.terms), [])
  h.restore({}, 'app', 'a'); assert.equal(h.terms.length, 9)
})
test('conversation search keeps recent history and records only valid result activation', () => {
  const source=fs.readFileSync(path.join(view,'ConversationSearchView.ets'),'utf8')
  const page=fs.readFileSync(path.join(view,'ConversationListPage.ets'),'utf8')
  for (const name of ['openContact','openTeam']) {
    const start=source.indexOf(`private ${name}`),body=source.slice(start,source.indexOf('\n  }',start))
    assert.match(body,/this\.onRemember\(this\.value\)/)
  }
  assert.match(source, /ForEach\(this\.recent/)
  assert.match(page,/ConversationSearchHistory/)
  assert.match(page,/entryMode: true, placeholder: \$r\('app.string.os_search'\)/)
})
test('exact identity searches still record only activated valid results', () => {
  const source = fs.readFileSync(path.join(__dirname,'../../contact_ui_os/src/main/ets/pages/IdentitySearchPage.ets'),'utf8')
  const submit = source.slice(source.indexOf('private async submit'), source.indexOf('private openResult'))
  assert.doesNotMatch(submit, /history\.remember/)
  assert.match(source, /this\.history\.remember\(query\)/)
})
