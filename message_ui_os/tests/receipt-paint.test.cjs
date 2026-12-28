const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.join(__dirname, '../src/main/ets/view')
function compile(code, globals) {
  const context = { exports: {}, ...globals }
  vm.runInNewContext(ts.transpileModule(code, { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  return context.exports
}
const geometry = compile(fs.readFileSync(path.join(root, 'MessagePresentation.ets'), 'utf8'), { require: () => ({}) })
const source = fs.readFileSync(path.join(root, 'MessageReadState.ets'), 'utf8')
function method(name) {
  const start = source.indexOf('  private ' + name + '(')
  if (start < 0) return ''
  let end = source.indexOf('{', start) + 1, depth = 1
  while (depth) { if (source[end] === '{') depth++; if (source[end] === '}') depth--; end++ }
  return source.slice(start, end).replace('private ', '')
}
const GREEN = 'rgba(34, 129, 58, 1)', BACKGROUND = 'rgba(237, 240, 246, 0.8)'
const { Painter } = compile('class Painter { ' + ['repaint', 'isRead'].map(method).join('\n') + ' }; exports.Painter = Painter', {
  ...geometry, $r: key => key,
  ColorMetrics: { resourceColor: key => ({ color: key.endsWith('os_receipt_green') ? GREEN : key.endsWith('os_receipt_background') ? BACKGROUND : 'unexpected-color' }) },
  Path2D: class { constructor(commands) { this.commands = commands } }
})
function painter(receipt, group = true, read = false) {
  const view = new Painter(), events = []
  view.ready = true; view.group = group; view.model = { receipt, p2pRead: read }
  view.getUIContext = () => ({ vp2px: value => value * 3 })
  view.context = {
    clearRect: (...rect) => events.push({ kind: 'clear', rect }),
    fill(path) { events.push({ kind: 'fill', color: this.fillStyle, commands: path.commands }) },
    stroke(path) { events.push({ kind: 'stroke', color: this.strokeStyle, width: this.lineWidth, commands: path.commands }) }
  }
  return { view, events }
}
test('partial group receipt paints the sector with the exact same resource green as its ring', () => {
  const p = painter({ readCount: 2, unreadCount: 3 })
  assert.equal(typeof p.view.repaint, 'function')
  p.view.repaint()
  const fills = p.events.filter(e => e.kind === 'fill')
  assert.equal(fills.length, 2)
  assert.equal(fills[0].color, BACKGROUND)
  assert.equal(fills[1].color, GREEN)
  assert.ok(fills[1].commands.includes('A 12 12'))
  assert.ok(p.events.filter(e => e.kind === 'stroke').every(e => e.color === GREEN && e.width === 3))
})
test('sent P2P and unknown or zero-read group receipts show an empty ring without inventing progress', () => {
  const unknown = painter(undefined); assert.equal(typeof unknown.view.repaint, 'function'); unknown.view.repaint()
  assert.deepEqual(unknown.events.map(e => e.kind), ['clear', 'fill', 'stroke'])
  for (const [receipt, group] of [[{ readCount: 0, unreadCount: 8 }, true], [undefined, false], [{ readCount: 0, unreadCount: 0 }, true]]) {
    const zero = painter(receipt, group); zero.view.repaint()
    assert.equal(zero.events.filter(e => e.kind === 'fill').length, 1)
    assert.equal(zero.events.filter(e => e.kind === 'stroke').length, 1)
    assert.equal(zero.events.find(e => e.kind === 'stroke').color, GREEN)
    assert.match(zero.events.find(e => e.kind === 'stroke').commands, /A 16.5 16.5/)
  }
})
test('all-read groups and P2P render the independent single-check SVG and leave no stale progress', () => {
  for (const [receipt, group, read] of [[{ readCount: 8, unreadCount: 0 }, true, false], [undefined, false, true]]) {
    const p = painter(receipt, group, read); assert.equal(typeof p.view.repaint, 'function'); p.view.repaint()
    assert.equal(p.view.isRead(), true)
    assert.deepEqual(p.events.map(e => e.kind), ['clear'])
  }
  assert.match(source, /Image\(\$r\('app\.media\.os_msg_receipt_read'\)\)/)
  assert.doesNotMatch(source, /paintChecks|receiptCheckPath|os_text_tertiary/)
  const asset = fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/resources/base/media/os_msg_receipt_read.svg'), 'utf8')
  assert.equal((asset.match(/<path\b/g) || []).length, 1, 'latest visual contains exactly one check')
  assert.match(asset, /viewBox="0 0 16 16"/)
  assert.match(asset, /d="M12\.5 5L6\.625 11L3\.5 7\.818"/)
  assert.match(asset, /stroke="#22813A"/)
  assert.match(asset, /stroke-width="1\.5"/)
})
test('drawing waits for Canvas ready and each SDK receipt update clears the previous sector', () => {
  const p = painter({ readCount: 1, unreadCount: 9 }); assert.equal(typeof p.view.repaint, 'function')
  p.view.ready = false; p.view.repaint(); assert.equal(p.events.length, 0)
  p.view.ready = true; p.view.repaint(); const first = p.events.find(e => e.kind === 'fill' && e.color === GREEN).commands
  p.events.length = 0; p.view.model.receipt = { readCount: 7, unreadCount: 3 }; p.view.repaint()
  assert.equal(p.events[0].kind, 'clear')
  assert.notEqual(p.events.find(e => e.kind === 'fill' && e.color === GREEN).commands, first)
})
