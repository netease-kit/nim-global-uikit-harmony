const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function presentation() {
  const context = { exports: {} }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ForwardPresentation.ts'), 'utf8'), { compilerOptions: { module: 1, target: 7 } }).outputText, context)
  return context.exports
}
test('forward accumulates targets, toggles only the tapped one and preserves prior snapshots', () => {
  const p = presentation(), a = new p.ForwardTarget('alice', true), b = new p.ForwardTarget('team', false)
  const selected = p.toggleForwardTarget([], a)
  assert.equal(selected[0], a)
  assert.deepEqual(Array.from(p.toggleForwardTarget(selected, a)), [])
  const both = p.toggleForwardTarget(selected, b)
  assert.deepEqual(Array.from(both, item => item.id), ['alice', 'team'])
  assert.deepEqual(Array.from(p.toggleForwardTarget(both, a), item => item.id), ['team'])
  assert.equal(selected[0], a, 'selection changes cannot mutate the previous render snapshot')
})
test('forward picker alphabetic rows keep SDK identities, deterministic boundaries and non-Latin fallback', () => {
  const file = path.join(__dirname, '../src/main/ets/view/ForwardPresentation.ts')
  assert.ok(fs.existsSync(file), 'the sheet needs a presentation projection over the original SDK objects')
  const context = { exports: {} }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { module: 1, target: 7 } }).outputText, context)
  const users = [{ name: 'Bella' }, { name: '阿里' }, { name: 'Alice' }, { name: 'Aaron' }, { name: '  ' }]
  const rows = context.exports.forwardSectionRows(users, user => user.name)
  assert.deepEqual(Array.from(rows, row => row.section), ['A', 'A', 'B', '#', '#'])
  assert.deepEqual(Array.from(rows, row => row.startsSection), [true, false, true, true, false])
  assert.equal(rows[0].item, users[3]); assert.equal(rows[1].item, users[2])
  assert.equal(users[0].name, 'Bella', 'sorting cannot mutate SDK-owned source order')
  assert.equal(context.exports.forwardSectionRows([], user => user.name).length, 0)
})
test('Recent Chats/Friends and Recent Chats/Groups share canonical SDK conversation keys', () => {
 const p=presentation(),friend=new p.ForwardTarget('alice',true,'self|1|alice'),recent=new p.ForwardTarget('self|1|alice',false,'self|1|alice')
 const group=new p.ForwardTarget('self|2|group',false,'self|2|group')
 const first=p.toggleForwardTarget([],friend),both=p.toggleForwardTarget(first,group)
 assert.equal(both.length,2);assert.equal(both[0],friend)
 assert.deepEqual(Array.from(p.toggleForwardTarget(both,recent),x=>x.key),['self|2|group'])
 assert.equal(p.toggleForwardTarget([group],new p.ForwardTarget('group-source',false,'self|2|group')).length,0)
})
