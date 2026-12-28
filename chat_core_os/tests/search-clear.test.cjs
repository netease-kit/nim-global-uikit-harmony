const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/OsSearchField.ets'), 'utf8')
function field() {
  const condition = source.match(/if \(([^\n]+)\) \{\n\s+Button\(\{ type: ButtonType.Circle/)[1]
  const clear = source.match(/\.accessibilityText\([^\n]+\)\.onClick\(\(\) => ([^\n]+)\)/)[1]
  const fields = source.slice(source.indexOf('  @Param value:'), source.indexOf('  /** 入口与输入'))
    .replace(/@(Param|Event|Local)\s*/g, '').replace(/@Monitor\([^\n]+\)\s*/g, '')
  const env = { exports: {}, $r: key => key, TextInputController: class {}, OsUiState: { shared: {} } }
  vm.runInNewContext(ts.transpileModule(`export class Field { ${fields} visible(){return ${condition}}; clear(){${clear}} }`, { compilerOptions: { module: 1, target: 9 } }).outputText, env)
  return new env.exports.Field()
}
test('every editable search shows clear for nonempty Latin, Chinese, Arabic and whitespace without opt-in', () => {
  const f = field()
  assert.equal(f.visible(), false)
  for (const value of ['text', '中文', 'محمد', ' ']) {
    f.value = value
    f.syncExternalValue()
    assert.equal(f.visible(), true, `clear must be available for ${JSON.stringify(value)}`)
  }
})
test('one clear action sends the empty query through the existing onChange and removes the button', () => {
  const f = field(), values = []
  f.value = 'history'
  f.onChange = value => { values.push(value); f.value = value }
  f.clear()
  assert.deepEqual(values, [''])
  assert.equal(f.visible(), false)
})

test('Contacts can opt in to clear-and-dismiss while other search inputs retain editing',()=>{
 const f=field(),calls=[];f.controller={stopEditing:()=>calls.push('stop')};f.getUIContext=()=>({getFocusController:()=>({clearFocus:()=>calls.push('focus')})});f.onChange=v=>calls.push(v)
 f.dismissKeyboardOnClear=true;f.clear();assert.deepEqual(calls,['','stop','focus'])
})
