const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/OsSearchField.ets'), 'utf8')
function field(value = '') {
  const methods = source.slice(source.indexOf('export struct OsSearchField'), source.indexOf('  /** 入口与输入'))
    .replace('export struct OsSearchField', 'export class OsSearchField')
    .replace(/@(Param|Event|Local)\s*/g, '').replace(/@Monitor\([^\n]+\)\s*/g, '') + '\n}'
  const input = source.match(/TextInput\((\{ text:[^\n]+\})\)/)[1]
  const clearVisible = source.match(/if \(([^\n]+)\) \{\n\s+Button\(\{ type: ButtonType.Circle/)[1]
  const context = { exports: {}, $r: key => key, OsUiState: { shared: {} }, TextInputController: class {},
    TextInput: props => props }
  vm.runInNewContext(ts.transpileModule(methods + `\nexport function nativeInput(){return TextInput(${input})}\nexport function visibleClear(){return ${clearVisible}}`,
    { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const f = new context.exports.OsSearchField(), changes = [], focus = []
  f.value = value
  f.onChange = text => changes.push(text)
  f.controller = { stopEditing: () => focus.push('stop') }
  f.getUIContext = () => ({ getFocusController: () => ({ clearFocus: () => focus.push('focus') }) })
  return { f, changes, focus, nativeText: () => context.exports.nativeInput.call(f).text,
    clearVisible: () => context.exports.visibleClear.call(f) }
}
test('the actual field builder uses an immediately editable local value before the parent parameter catches up', () => {
  const h = field('old')
  assert.equal(typeof h.f.aboutToAppear, 'function')
  h.f.aboutToAppear(); assert.equal(h.nativeText(), 'old')
  h.f.onInput('17'); h.f.onInput('170')
  assert.equal(h.f.value, 'old', 'parent propagation is deliberately delayed')
  assert.equal(h.nativeText(), '170', 'native TextInput must read the latest local input')
  assert.deepEqual(h.changes, ['17', '170'])
})
test('delayed parent echoes update the field without emitting another search or a feedback loop', () => {
  const h = field('old')
  assert.equal(typeof h.f.onInput, 'function')
  h.f.aboutToAppear(); h.f.onInput('17'); h.f.onInput('170'); h.f.onInput('170')
  for (const text of ['17', '170']) {
    h.f.value = text; h.f.syncExternalValue(); h.f.onInput(text)
  }
  assert.equal(h.nativeText(), '170')
  assert.deepEqual(h.changes, ['17', '170'])
})
test('clear empties the native builder and clear affordance immediately, while retaining the optional dismiss behavior', () => {
  for (const dismiss of [false, true]) {
    const h = field('20261')
    assert.equal(typeof h.f.onInput, 'function')
    h.f.aboutToAppear(); h.f.dismissKeyboardOnClear = dismiss
    h.f.clearQuery()
    assert.equal(h.f.value, '20261', 'the external parameter has not propagated yet')
    assert.equal(h.nativeText(), '')
    assert.equal(h.clearVisible(), false)
    h.f.onInput('')
    h.f.value = ''; h.f.syncExternalValue(); h.f.onInput('')
    assert.deepEqual(h.changes, [''])
    assert.deepEqual(h.focus, dismiss ? ['stop', 'focus'] : [])
  }
})
test('external history selection replaces local text once and its native echo never reissues the query', () => {
  const h = field('')
  assert.equal(typeof h.f.syncExternalValue, 'function')
  h.f.aboutToAppear(); h.f.onInput('170')
  h.f.value = 'history term'; h.f.syncExternalValue()
  assert.equal(h.nativeText(), 'history term')
  h.f.onInput('history term')
  assert.deepEqual(h.changes, ['170'])
  h.f.onInput('history terms')
  assert.deepEqual(h.changes, ['170', 'history terms'])
})

test('typing then immediately deleting back to the old external query publishes both user edits before parent echoes', () => {
  const h = field('17')
  h.f.aboutToAppear()
  h.f.onInput('170')
  h.f.onInput('17')
  assert.equal(h.f.value, '17', 'the parent still has its old value while both native edits occur')
  assert.equal(h.nativeText(), '17')
  assert.deepEqual(h.changes, ['170', '17'], 'returning to the old external value is a real edit, not a programmatic echo')
  for (const text of h.changes.slice()) {
    h.f.value = text; h.f.syncExternalValue(); h.f.onInput(text)
  }
  assert.equal(h.nativeText(), '17', 'the final parent echo must not resurrect the deleted zero')
  assert.deepEqual(h.changes, ['170', '17'], 'native echoes must not publish extra searches')
})
