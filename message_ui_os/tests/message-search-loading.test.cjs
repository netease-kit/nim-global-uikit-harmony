const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessageSearchPage.ets'), 'utf8')
const method = source.slice(source.indexOf('  private search('), source.indexOf('  private selectCategory('))

function page() {
  const queries = [], resolveHolder = {}
  const context = { exports: {}, queries, resolveHolder }
  vm.runInNewContext(ts.transpileModule(`export class Page {
    category = 0;
    session = { searchText: '', searchResults: ['old'], searchLoading: false, searchFailed: true, searchHasMore: true };
    state = { searchText(session, text) {
      text = text === undefined ? session.searchText : text;
      queries.push(text);
      session.searchLoading = true;
      return new Promise(resolve => { resolveHolder.resolve = () => { session.searchLoading = false; resolve() } });
    } };
    ${method}
  }`, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  return { p: new context.exports.Page(), queries, resolveHolder }
}

test('typing a message keyword immediately starts the API request and enters loading', async () => {
  const h = page()
  h.p.search('Design')
  assert.deepEqual(h.queries, ['Design'], 'every input sends the API request immediately, with no debounce timer')
  assert.equal(h.p.session.searchText, 'Design')
  assert.equal(h.p.session.searchLoading, true, 'loading is driven by the search state before the API returns')
  assert.equal(h.p.session.searchResults.length, 0, 'old results must not mask the loading state')
  assert.equal(h.p.session.searchHasMore, false)
  assert.equal(h.p.session.searchFailed, false)
  h.resolveHolder.resolve()
  await Promise.resolve()
  assert.equal(h.p.session.searchLoading, false)
  assert.ok(!source.includes('350') && !source.includes('setTimeout') && !source.includes('searchPending'))
  assert.match(source, /loading: this\.session\.searchLoading, retry: this\.session\.searchFailed/)
})

test('a newer keyword starts a new request without debounce and keeps its loading state', () => {
  const h = page()
  h.p.search('De')
  h.p.search('Design')
  assert.deepEqual(h.queries, ['De', 'Design'])
  assert.equal(h.p.session.searchText, 'Design')
  assert.equal(h.p.session.searchLoading, true)
  assert.equal(h.p.session.searchResults.length, 0)
})
