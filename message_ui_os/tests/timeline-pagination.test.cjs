const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.join(__dirname, '../src/main/ets')
function compile(source, dependencies = {}) {
  const context = { exports: {}, ObservedV2: value => value, Trace: () => {},
    DataOperationType: { ADD: 'add', DELETE: 'delete', RELOAD: 'reload' },
    require: name => dependencies[name] }
  vm.runInNewContext(ts.transpileModule(source, {
    compilerOptions: { target: 9, module: 1, experimentalDecorators: true }
  }).outputText, context)
  return context.exports
}
const rows = compile(fs.readFileSync(path.join(root, 'view/TimelineRows.ets'), 'utf8'))
const dataFile = path.join(root, 'view/TimelineDataSource.ets')
const { TimelineDataSource } = fs.existsSync(dataFile) ? compile(fs.readFileSync(dataFile, 'utf8'), { './TimelineRows': rows }) : {}
const page = fs.readFileSync(path.join(root, 'pages/ChatPage.ets'), 'utf8')
function model(id, time = 1000000, sender = 'sender') {
  return { message: { messageClientId: id, createTime: time, senderId: sender }, recalled: false }
}
function source() {
  assert.equal(typeof TimelineDataSource, 'function', 'chat needs a persistent keyed LazyForEach data source')
  return new TimelineDataSource()
}
function batches(data) {
  const result = []
  data.registerDataChangeListener({ onDatasetChange: operations => result.push(JSON.parse(JSON.stringify(operations))) })
  return result
}
test('actual page adjacency callbacks perform linear ID reads for a whole history', t => {
  const method = name => {
    const start = page.indexOf('  private ' + name + '('), brace = page.indexOf('{', start)
    let depth = 1, end = brace + 1
    for (; depth; end++) { if (page[end] === '{') depth++; if (page[end] === '}') depth-- }
    return page.slice(start, end).replace(/private\s+/, '')
  }
  const { showMessageTime } = compile(fs.readFileSync(path.join(root, 'logic/MessageBehavior.ts'), 'utf8'))
  // Method compilation uses the same global helper as the actual page.
  const code = ['previousMessage', 'showAvatar', 'showDate'].map(method).join('\n')
  const context = { exports: {}, showMessageTime }
  vm.runInNewContext(ts.transpileModule('export class Page {' + code + '}', { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  let reads = 0
  const messages = Array.from({ length: 1000 }, (_, index) => {
    const item = model('m' + index, 1000000 + index)
    Object.defineProperty(item.message, 'messageClientId', { get() { reads++; return 'm' + index } })
    return item
  })
  const instance = new context.exports.Page()
  instance.session = { messages }
  if (TimelineDataSource) { instance.timelineData = source(); instance.timelineData.update(messages) }
  reads = 0
  for (const item of messages) { instance.showAvatar(item); instance.showDate(item); instance.showDate(item) }
  t.diagnostic(`1000 rows / three callbacks: ${reads} messageClientId reads`)
  assert.ok(reads <= messages.length * 6, `expected <=6000 ID reads, observed ${reads}`)
})
test('prepend retains row and native entity identity and emits one bounded add batch', () => {
  const data = source(), events = batches(data)
  const messages = Array.from({ length: 1000 }, (_, index) => model('m' + index))
  data.update(messages)
  const retained = data.getData(500), first = data.getData(0)
  events.length = 0
  const earlier = [model('earlier1'), model('earlier2')]
  data.update(earlier.concat(messages))
  assert.equal(data.getData(502), retained)
  assert.equal(data.getData(502).models[0], messages[500])
  assert.equal(data.getData(2), first)
  assert.equal(data.previous(messages[0]), earlier[1])
  assert.equal(data.indexOf('m500'), 502)
  assert.deepEqual(events, [[{ type: 'add', index: 0, count: 2 }]])
  assert.equal(data.getData(502).key, 'm500')
})
test('append, replacement and in-place mutations preserve stable rows without reload', () => {
  const data = source(), events = batches(data), a = model('a'), b = model('b')
  data.update([a, b]); const retained = data.getData(1); events.length = 0
  const c = model('c'); data.update([a, b, c])
  assert.deepEqual(events, [[{ type: 'add', index: 2, count: 1 }]])
  events.length = 0
  const replacement = model('b', 1000300, 'other')
  data.update([a, replacement, c])
  assert.equal(data.getData(1), retained)
  assert.equal(retained.models[0], replacement)
  assert.equal(data.previous(c), replacement)
  assert.deepEqual(events, [])
  replacement.recalled = true
  assert.equal(data.previous(c).recalled, true, 'adjacency keeps the observed original model')
})
test('delete, insertion, reorder, clear and conversation reset remove stale adjacency', () => {
  const data = source(), events = batches(data), a = model('a'), b = model('b'), c = model('c')
  data.update([a, b, c]); const retained = data.getData(1); events.length = 0
  data.update([b, c])
  assert.deepEqual(events, [[{ type: 'delete', index: 0, count: 1 }]])
  assert.equal(data.previous(b), undefined); assert.equal(data.previous(a), undefined)
  const inserted = model('inserted'); data.update([b, inserted, c])
  assert.equal(data.previous(c), inserted)
  data.update([c, inserted, b])
  assert.equal(data.getData(2), retained); assert.equal(data.previous(b), inserted)
  assert.equal(data.previous(c), undefined); assert.equal(data.indexOf('missing'), -1)
  data.update([])
  assert.equal(data.totalCount(), 0); assert.equal(data.previous(b), undefined)
  data.update([model('new-conversation')])
  assert.equal(data.indexOf('b'), -1)
})
test('repeated equal snapshots allocate no rows or notifications and listener removal works', () => {
  const data = source(), messages = [model('a'), model('b')]
  const events = [], listener = { onDatasetChange: operations => events.push(operations) }
  data.registerDataChangeListener(listener); data.registerDataChangeListener(listener)
  data.update(messages); assert.equal(events.length, 1)
  const retained = data.getData(0); events.length = 0
  data.update(messages.slice())
  assert.equal(data.getData(0), retained); assert.equal(events.length, 0)
  data.unregisterDataChangeListener(listener); data.update([]); assert.equal(events.length, 0)
})
test('page uses lazy stable IDs, native prepend anchoring and one renderer without scroll-wide geometry queries', () => {
  assert.match(page, /LazyForEach\(this\.timelineData,/)
  assert.doesNotMatch(page, /ForEach\(this\.rows\(\)/)
  assert.match(page, /\(row: TimelineRow\): string => row\.key/)
  assert.match(page, /\.maintainVisibleContentPosition\(true\)/)
  assert.match(page, /timelineData\.indexOf\(anchorId\)/)
  assert.equal((page.match(/MessageRow\(\{/g) || []).length, 1)
  assert.ok(page.includes('this.messageItem(row.models[0])'), 'same-ID Model replacements must update the renderer directly')
  assert.ok(!page.includes('ForEach(row.models'), 'an inner stable-ID ForEach would retain the replaced Model callback')
  assert.doesNotMatch(page, /getRectangleById/)
  const row = fs.readFileSync(path.join(root, 'view/MessageRow.ets'), 'utf8')
  assert.match(row, /\.id\(`message-source-\$\{this\.model\.message\.messageClientId\}`\)/)
  assert.doesNotMatch(row, /getRectangleById/)
})
