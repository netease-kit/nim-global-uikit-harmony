const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const src = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessageSearchPage.ets'), 'utf8')
const method = src.slice(src.indexOf('  private search('), src.indexOf('  private selectCategory('))
function page() {
  const queries = [], env = { exports: {} }
  vm.runInNewContext(ts.transpileModule(`export class Page { session={searchText:'old',searchResults:['old result'],searchLoading:true,searchFailed:true}; state={searchText:(session,text)=>{queries.push(text);session.searchResults=[];session.searchLoading=false}}; ${method} }`,
    { compilerOptions: { module: 1, target: 9 } }).outputText, { ...env, queries })
  return { p: new env.exports.Page(), queries }
}
test('clearing history search immediately uses the existing empty-query state contract', () => {
  const h = page(); h.p.search('')
  assert.deepEqual(h.queries, [''], 'use existing empty-query state contract to invalidate an in-flight ticket')
  assert.equal(h.p.session.searchText, '')
  assert.equal(h.p.session.searchLoading, false)
  assert.equal(h.p.session.searchFailed, false)
  assert.equal(h.p.session.searchResults.length, 0)
  assert.ok(!src.includes('setTimeout'), 'search must not use debounce timers')
})
