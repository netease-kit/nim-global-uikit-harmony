const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function load(name) {
  const file = path.join(__dirname, '../src/main/ets/utils', `${name}.ets`)
  assert.ok(fs.existsSync(file), '统一人员搜索投影必须存在')
  const ctx = { exports: {}, require: id => id === './OsIdentity' ? load('OsIdentity') : {} }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { module: 1, target: 9 } }).outputText, ctx)
  return ctx.exports
}
test('主名称命中保留备注，忽略大小写和查询两端空格', () => {
  const { osPersonSearch } = load('OsPersonSearch')
  const result = osPersonSearch('user123', ' ALI ', { name: 'Alice' }, { alias: 'Alice Work' }, { teamNick: 'Alice Team' })
  assert.equal(result.primaryText, 'Alice Work'); assert.equal(result.primaryMatched, true)
  assert.equal(result.secondaryText, ''); assert.equal(result.matches, true)
})
test('隐藏群昵称、用户昵称或账号命中以次行显示，不替换主名称', () => {
  const { osPersonSearch } = load('OsPersonSearch')
  for (const [query, expected] of [['TEAM', 'Group Team'], ['profile', 'Profile Name'], ['123', 'user123']]) {
    const result = osPersonSearch('user123', query, { name: 'Profile Name' }, { alias: 'Work' }, { teamNick: 'Group Team' })
    assert.equal(result.primaryText, 'Work'); assert.equal(result.primaryMatched, false)
    assert.equal(result.secondaryText, expected); assert.equal(result.matches, true)
  }
})
test('本人忽略好友备注；缺失资料回退账号；不把查询当作正则', () => {
  const { osPersonSearch } = load('OsPersonSearch')
  assert.equal(osPersonSearch('self', 'alias', { name: 'Name' }, { alias: 'Alias' }, undefined, true).matches, false)
  assert.equal(osPersonSearch('self', 'SELF').primaryMatched, true)
  assert.equal(osPersonSearch('a.*b', '.*').matches, true)
  assert.equal(osPersonSearch('Alice', '.*').matches, false)
  const empty = osPersonSearch('id', '  ', undefined, { userProfile: { name: 'Fallback' } })
  assert.equal(empty.primaryText, 'Fallback'); assert.equal(empty.matches, true)
  assert.equal(empty.primaryMatched, false); assert.equal(empty.secondaryText, '')
})
test('长名称匹配居中截取，保留命中大小写且不拆代理对', () => {
  const { osSearchSegments } = load('OsPersonSearch')
  const result = osSearchSegments('abcdefghijklmnopAliceqrstuvwxyz', 'ALICE')
  assert.equal(result.matchedText, 'Alice'); assert.ok(result.startText.startsWith('…')); assert.ok(result.endText.endsWith('…'))
  const emoji = osSearchSegments('😀😀😀😀😀😀😀😀Alice😀😀😀😀😀😀😀😀', 'alice')
  assert.equal(emoji.matchedText, 'Alice')
  for (const text of [emoji.startText, emoji.endText]) {
    assert.ok(!/^[\uDC00-\uDFFF]|[\uD800-\uDBFF]$/.test(text))
  }
  assert.equal(osSearchSegments('علي محمد', 'محمد').matchedText, 'محمد')
  assert.equal(osSearchSegments('中文昵称', '昵称').matchedText, '昵称')
  assert.equal(osSearchSegments('Alice', '').startText, 'Alice')
  assert.equal(osSearchSegments('Alice', 'bob').startText, 'Alice')
})
test('大小写归一化扩展不使原始名称的高亮错位', () => {
  const { osSearchSegments } = load('OsPersonSearch')
  assert.equal(osSearchSegments('İbrahim Alice', 'Alice').matchedText, 'Alice')
  assert.equal(osSearchSegments('İbrahim', 'bra').matchedText, 'bra')
  assert.equal(osSearchSegments('İbrahim', 'İ').matchedText, 'İ')
})
