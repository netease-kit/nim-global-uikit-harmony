const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file = path.join(__dirname, '../src/main/ets/custom/GuessPayload.ts')
let protocol = {}
if (fs.existsSync(file)) {
  const context = { exports: {} }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  protocol = context.exports
}
test('Android GuessAttachment type1/value1..3 wire payload round trips unchanged', () => {
  assert.equal(typeof protocol.guessRaw, 'function')
  for (const value of [1, 2, 3]) {
    assert.deepEqual(JSON.parse(protocol.guessRaw(value)), { type: 1, data: { value } })
    assert.equal(protocol.parseGuess(JSON.stringify({ type: 1, data: { value } })), value)
  }
})
test('only guess attachments are claimed; 101/102 and customer messages keep their handlers', () => {
  assert.equal(typeof protocol.parseGuess, 'function')
  for (const raw of [undefined, '', '{', 'null', '[]', '{}', '{"type":1}', '{"type":101,"data":{"value":2}}', '{"type":102,"data":{"value":3}}', '{"type":99,"data":{"value":1}}', '{"type":1,"data":{"title":"Invoice"}}']) {
    assert.equal(protocol.parseGuess(raw), undefined)
  }
  assert.equal(protocol.parseGuess('{"type":1,"data":{"value":9}}'), undefined, 'unknown payload stays available to customer extension')
  assert.throws(() => protocol.guessRaw(4))
})
test('each Android-sized random interval maps to exactly one fixed result', () => {
  assert.equal(typeof protocol.randomGuess, 'function')
  for (const [random, expected] of [[0, 1], [0.33332, 1], [1 / 3, 2], [0.66666, 2], [2 / 3, 3], [0.999999, 3]]) {
    assert.equal(protocol.randomGuess(random), expected)
  }
})

// 会议范围移除猜拳发送入口；保留历史接收协议回归。
