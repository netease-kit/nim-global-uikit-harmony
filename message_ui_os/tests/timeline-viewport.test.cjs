const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const test = require('node:test'), assert = require('node:assert/strict')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.join(__dirname, '../src/main/ets')
const page = fs.readFileSync(path.join(root, 'pages/ChatPage.ets'), 'utf8')
const context = { exports: {} }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(root, 'logic/TimelinePosition.ets'), 'utf8'), {
  compilerOptions: { target: 9, module: 1 }
}).outputText, context)
const { TimelinePosition } = context.exports

function method(name) {
  const start = page.indexOf('  private ' + name + '(')
  assert.ok(start >= 0, `the page needs ${name}`)
  let end = page.indexOf('{', start) + 1, depth = 1
  while (depth && end < page.length) {
    if (page[end] === '{') depth++
    if (page[end] === '}') depth--
    end++
  }
  return page.slice(start, end).replace('private ', '')
}

function setup() {
  const methods = ['followTimelineViewport', 'onTimelineSizeChanged', 'onComposerSizeChanged', 'queueTimelineLayout']
  const sandbox = { exports: {}, ScrollAlign: { END: 'end', CENTER: 'center' },
    TimelineLayout: class { constructor(apply) { this.apply = apply } } }
  vm.runInNewContext(ts.transpileModule('export class Page {' + methods.map(method).join('\n') + '}', {
    compilerOptions: { target: 9, module: 1 }
  }).outputText, sandbox)
  const p = new sandbox.exports.Page(), frames = [], scrolls = []
  p.timeline = new TimelinePosition(); p.timeline.reset(); p.timeline.complete()
  p.timelineData = { totalCount: () => 20, indexOf: () => 7 }
  p.session = { messages: Array.from({ length: 20 }, (_, i) => i) }
  p.pageVisible = true; p.frameScheduled = false; p.composerHeight = 58; p.changingPanel = false; p.session.panel = 0; p.timelineOffset = 0
  p.getUIContext = () => ({ postFrameCallback: frame => frames.push(frame) })
  p.scroller = { scrollToIndex: (...args) => scrolls.push(args) }
  return { p, frames, scrolls }
}

test('keyboard resize follows the last item in the current layout turn without scheduling a second-frame jump', () => {
  const { p, frames, scrolls } = setup()
  p.onTimelineSizeChanged({ width: 402, height: 800 }, { width: 402, height: 480 })
  assert.deepEqual(scrolls, [[19, false, 'end']])
  assert.equal(frames.length, 0)
  assert.equal(p.timeline.hasPending, false)
  p.onTimelineSizeChanged({ width: 402, height: 480 }, { width: 402, height: 800 })
  assert.equal(scrolls.length, 2, 'keyboard dismissal follows in the same synchronous path')
})

test('multi-line composer growth and collapse follow once, while identical size notifications cannot form a layout loop', () => {
  const { p, frames, scrolls } = setup()
  p.onComposerSizeChanged({ height: 58 }, { height: 130 })
  assert.equal(p.composerHeight, 130)
  assert.equal(scrolls.length, 1)
  p.onComposerSizeChanged({ height: 130 }, { height: 130 })
  p.onTimelineSizeChanged({ width: 402, height: 480 }, { width: 402, height: 480 })
  assert.equal(scrolls.length, 1)
  p.onComposerSizeChanged({ height: 130 }, { height: 58 })
  assert.equal(scrolls.length, 2)
  assert.equal(frames.length, 0)
})

test('history readers and a pending quote/search anchor retain their position and never become bottom followers', () => {
  const { p, frames, scrolls } = setup()
  p.timeline.observeUserPosition(false)
  p.onTimelineSizeChanged({ width: 402, height: 800 }, { width: 402, height: 480 })
  p.onComposerSizeChanged({ height: 58 }, { height: 130 })
  assert.equal(p.timeline.followingLatest, false)
  assert.equal(p.timeline.hasPending, false)
  p.timeline.requestAnchor('quoted')
  p.onTimelineSizeChanged({ width: 402, height: 480 }, { width: 402, height: 800 })
  assert.equal(p.timeline.anchorId, 'quoted')
  assert.equal(p.timeline.followingLatest, false)
  assert.deepEqual(scrolls, [])
  assert.deepEqual(frames, [])
})

test('a previously queued data layout cannot add a late snap after the viewport already aligned the list', () => {
  const { p, frames, scrolls } = setup()
  p.timeline.requestLatest(); p.queueTimelineLayout()
  assert.equal(frames.length, 1)
  assert.equal(scrolls.length, 0, 'message data still waits for its render frame')
  p.onTimelineSizeChanged({ width: 402, height: 800 }, { width: 402, height: 480 })
  assert.equal(scrolls.length, 1)
  frames[0].apply()
  assert.equal(scrolls.length, 1)
  assert.equal(p.frameScheduled, false)
})

test('hidden, empty and unmeasured viewports do not scroll, and their entry intent remains available', () => {
  for (const state of ['hidden', 'empty', 'unmeasured']) {
    const { p, scrolls } = setup()
    if (state === 'hidden') p.pageVisible = false
    if (state === 'empty') p.session.messages = []
    p.timeline.requestLatest()
    p.onTimelineSizeChanged({ width: 402, height: 800 }, { width: 402, height: state === 'unmeasured' ? 0 : 480 })
    assert.equal(scrolls.length, 0, state)
    assert.equal(p.timeline.pendingLatest, true, state)
  }
})
