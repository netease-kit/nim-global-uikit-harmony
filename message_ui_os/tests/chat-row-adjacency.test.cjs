const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.join(__dirname, '../src/main/ets')
const source = fs.readFileSync(path.join(root, 'pages/ChatPage.ets'), 'utf8')
function compiled(source, globals = {}) {
  const context = { exports: {}, ObservedV2: value => value, Trace: () => {}, ...globals }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  return context.exports
}
const { showMessageTime } = compiled(fs.readFileSync(path.join(root, 'logic/MessageBehavior.ts'), 'utf8'))
const { displayTimelineRows } = compiled(fs.readFileSync(path.join(root, 'view/TimelineRows.ets'), 'utf8'))
const timelineRows = compiled(fs.readFileSync(path.join(root, 'view/TimelineRows.ets'), 'utf8'))
const { TimelineDataSource } = compiled(fs.readFileSync(path.join(root, 'view/TimelineDataSource.ets'), 'utf8'), {
  require: name => timelineRows,
  DataOperationType: { ADD: 'add', DELETE: 'delete', RELOAD: 'reload' }
})
function extract(name, code = source) {
  const start = code.indexOf('  private ' + name + '(')
  if (start < 0) return ''
  const brace = code.indexOf('{', start); let depth = 1; let end = brace + 1
  for (; depth; end++) { if (code[end] === '{') depth++; if (code[end] === '}') depth-- }
  return code.slice(start, end).replace(/private\s+/, '')
}
const avatar = source.match(/showAvatar: (this\.showAvatar\([^)]*\))/)[1]
const bodyDate = source.match(/startsAfterTime: (this\.showDate\([^)]*\))/)[1]
const timestamp = source.match(/if \((this\.showDate\([^)]*\))\) \{/)[1]
const { Page } = compiled('class Page { ' + ['showAvatar', 'showDate', 'previousMessage'].map(name => extract(name)).join('\n') +
  ' render(row) { const model = row.models[0]; const index = row.startIndex; return { avatar: ' + avatar + ', date: ' + timestamp + ', bodyDate: ' + bodyDate + ' } } }; exports.Page = Page', { showMessageTime })
function model(id, time = 1000000, sender = 'sender', recalled = false) {
  return { message: { messageClientId: id, createTime: time, senderId: sender }, recalled }
}
function page(messages) {
  const page = new Page(); page.timelineData = new TimelineDataSource()
  let current = messages
  page.timelineData.update(current)
  page.session = { get messages() { return current }, set messages(value) { current = value; page.timelineData.update(value) } }
  return page
}
function flags(page, row) { return JSON.parse(JSON.stringify(page.render(row))) }
const firstFlags = { avatar: true, date: true, bodyDate: true }
test('actual timestamp and body callbacks survive a retained last row after an earlier deletion', () => {
  const a = model('a'), b = model('b', 1001000); const p = page([a, b])
  const retained = displayTimelineRows(p.session.messages, [], false)[1]
  assert.deepEqual(flags(p, retained), { avatar: false, date: false, bodyDate: false })
  p.session.messages = [b]
  assert.deepEqual(flags(p, retained), firstFlags)
})
test('actual retained callbacks survive removing their Model and then an empty timeline', () => {
  const a = model('a'), b = model('b'); const p = page([a, b])
  const retained = displayTimelineRows(p.session.messages, [], false)[1]
  p.session.messages = [a]
  assert.deepEqual(flags(p, retained), firstFlags)
  p.session.messages = []
  assert.deepEqual(flags(p, retained), firstFlags)
  assert.equal(displayTimelineRows(p.session.messages, [], false).length, 0)
})
test('retained callbacks use the correct predecessor after insertion instead of the old numeric position', () => {
  const a = model('a', 1000000, 'other'), b = model('b', 1001000), inserted = model('inserted', 1000500); const p = page([a, b])
  const retained = displayTimelineRows(p.session.messages, [], false)[1]
  p.session.messages = [a, inserted, b]
  assert.deepEqual(flags(p, retained), { avatar: false, date: false, bodyDate: false })
})
test('retained callbacks find their Model after deleting an earlier row while its old index stays in bounds', () => {
  const a = model('a'), b = model('b', 1001000), c = model('c', 1002000, 'other'); const p = page([a, b, c])
  const retained = displayTimelineRows(p.session.messages, [], false)[1]
  p.session.messages = [b, c]
  assert.deepEqual(flags(p, retained), firstFlags)
})
test('current callbacks preserve sender, recall, three-minute avatar, and five-minute/day time grouping', () => {
  for (const [prior, current, avatar, date] of [
    [model('a'), model('b', 1001000), false, false],
    [model('a'), model('b', 1001000, 'other'), true, false],
    [model('a', 1000000, 'sender', true), model('b', 1001000), true, false],
    [model('a'), model('b', 1180000), false, false],
    [model('a'), model('b', 1180001), true, false],
    [model('a'), model('b', 1300000), true, false],
    [model('a'), model('b', 1300001), true, true],
    [model('a', new Date(2026, 11, 8, 23, 59).getTime()), model('b', new Date(2026, 11, 9, 0, 0).getTime()), false, true]
  ]) {
    const p = page([prior, current]); const row = displayTimelineRows(p.session.messages, [], false)[1]
    assert.deepEqual(flags(p, row), { avatar, date, bodyDate: date })
  }
})
test('timestamp, avatar and body callbacks all pass their Model and never the captured timeline index', () => {
  assert.equal(avatar, 'this.showAvatar(model)')
  assert.equal(bodyDate, 'this.showDate(model)')
  assert.equal(timestamp, 'this.showDate(row.models[0])')
  assert.match(source, /private messageItem\(model: MessageModel\)/)
  assert.match(source, /this\.messageItem\(row\.models\[0\]\)/)
  assert.doesNotMatch(extract('showAvatar') + extract('showDate'), /session\.messages\[/)
})

const mergeSource = fs.readFileSync(path.join(root, 'pages/MergeDetailPage.ets'), 'utf8')
const mergeTimestamp = mergeSource.match(/ {18}if \(([^\n]+)\) \{/)[1]
const mergeBodyDate = mergeSource.match(/startsAfterTime: ([^\n]+),\n/)[1]
const { MergePage } = compiled('class MergePage { ' + extract('showDate', mergeSource) +
  ' render(item, index) { return { date: ' + mergeTimestamp + ', bodyDate: ' + mergeBodyDate + ' } } }; exports.MergePage = MergePage', { showMessageTime })
function mergePage(messages) { const page = new MergePage(); page.model = { mergeMessages: messages }; return page }
function mergeFlags(page, item, capturedIndex) { return JSON.parse(JSON.stringify(page.render(item, capturedIndex))) }
test('actual merge timestamp and body callbacks survive array shortening with the old last-row index', () => {
  const a = model('a'), b = model('b', 1001000), c = model('c', 1002000)
  const p = mergePage([a, b, c]); assert.deepEqual(mergeFlags(p, c, 2), { date: false, bodyDate: false })
  p.model.mergeMessages = [c]
  assert.deepEqual(mergeFlags(p, c, 2), { date: true, bodyDate: true })
})
test('actual retained merge callbacks tolerate an empty list or an absent parent Model', () => {
  const item = model('retained'); const p = mergePage([])
  assert.deepEqual(mergeFlags(p, item, 2), { date: true, bodyDate: true })
  p.model = undefined
  assert.deepEqual(mergeFlags(p, item, 2), { date: true, bodyDate: true })
})
test('actual retained merge callbacks locate the current predecessor after reordering', () => {
  const a = model('a'), b = model('b', 1001000), c = model('c', 1002000); const p = mergePage([a, b, c])
  p.model.mergeMessages = [b, a, c]
  assert.deepEqual(mergeFlags(p, b, 1), { date: true, bodyDate: true })
})
test('current merge callbacks retain five-minute and cross-day time grouping', () => {
  for (const [before, current] of [[1000000, 1300000], [1000000, 1300001],
    [new Date(2026, 11, 8, 23, 59).getTime(), new Date(2026, 11, 9, 0, 0).getTime()]]) {
    const a = model('a', before), b = model('b', current); const p = mergePage([a, b])
    assert.deepEqual(mergeFlags(p, b, 1), { date: showMessageTime(current, before), bodyDate: showMessageTime(current, before) })
  }
})
test('both merge callbacks use the stable item without keeping a ForEach index', () => {
  assert.equal(mergeTimestamp, 'this.showDate(item)')
  assert.equal(mergeBodyDate, 'this.showDate(item)')
  assert.match(mergeSource, /ForEach\(this\.model\.mergeMessages, \(item: MessageModel\) =>/)
  assert.doesNotMatch(mergeSource, /mergeMessages\[index/)
})
