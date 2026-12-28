const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file = path.join(__dirname, '../src/main/ets/view/ComposerPanelLayout.ets')
function setup() {
  assert.ok(fs.existsSync(file), 'panel layout must share one real viewport and one motion entry')
  const sandbox = { exports: {}, Curve: { EaseOut: 'easeOut' }, require: () => ({ ComposerPanel: { None: 0, Emoji: 1, Attachments: 2 } }) }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { module: 1, target: 9 } }).outputText, sandbox)
  return sandbox.exports
}
test('panel extent includes the same editor safe spacing as the rendered composer', () => {
  const { composerPanelExtent, composerBottomPadding } = setup()
  assert.equal(composerPanelExtent(2, false) - composerPanelExtent(0, false), 276)
  assert.equal(composerPanelExtent(0, false) - composerPanelExtent(2, false), -276)
  assert.equal(composerPanelExtent(2, true) - composerPanelExtent(0, true), 280)
  assert.equal(composerBottomPadding(false, 0), 12)
  assert.equal(composerBottomPadding(false, 2), 8)
  assert.equal(composerBottomPadding(true, 0), 8)
})
test('both close paths apply final layout before aligning and moving the list and editor together', () => {
  const { animateComposerPanel } = setup()
  for (const delta of [276, -276]) {
    const trace = []
    const context = { animateTo: (options, apply) => { trace.push(['animation', options.duration]); apply() } }
    animateComposerPanel(context, delta, () => trace.push(['layout']), () => trace.push(['align']), value => trace.push(['offset', value]))
    assert.deepEqual(trace, [['animation', 0], ['layout'], ['animation', 0], ['align'], ['offset', delta], ['animation', 180], ['offset', 0]])
  }
})
test('page coordinator aligns after the new inset exists and uses the same delta for both surfaces', () => {
  const lib = setup(), page = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/ChatPage.ets'), 'utf8')
  const start = page.indexOf('  private changePanel('); assert.ok(start >= 0)
  let end = page.indexOf('{', start) + 1, depth = 1
  while (depth) { if (page[end] === '{') depth++; if (page[end] === '}') depth--; end++ }
  const sandbox = { exports: {}, ...lib }
  vm.runInNewContext(ts.transpileModule('export class Page {' + page.slice(start, end).replace('private ', '') + '}', { compilerOptions: { target: 9, module: 1 } }).outputText, sandbox)
  for (const follow of [true, false]) {
    const p = new sandbox.exports.Page(), trace = []
    p.session = { panel: 0, inputAllowed: true, selecting: false }; p.composerHeight = 58; p.editing = false; p.pageVisible = true
    p.timeline = { followingLatest: follow, anchorId: '' }; p.timelineOffset = 0; p.composerOffset = 0
    p.followTimelineViewport = () => trace.push(['align', p.composerHeight])
    p.getUIContext = () => ({ animateTo: (options, apply) => { apply(); trace.push(['frame', options.duration, p.composerHeight, p.timelineOffset, p.composerOffset]) } })
    p.changePanel(2)
    assert.equal(p.composerHeight, 334)
    assert.equal(p.changingPanel, false)
    assert.ok(trace.some(e => e[0] === 'frame' && e[1] === 0 && e[4] === 276 && e[3] === (follow ? 276 : 0)))
    assert.equal(trace.filter(e => e[0] === 'align').length, follow ? 1 : 0)
    if (follow) assert.deepEqual(trace.find(e => e[0] === 'align'), ['align', 334])
    const count = trace.length; p.changePanel(2); assert.equal(trace.length, count)
    p.changePanel(0); assert.equal(p.composerHeight, 58)
    assert.equal(p.timelineOffset, 0); assert.equal(p.composerOffset, 0)
  }
  for (const mode of ['hidden', 'blocked', 'selecting']) {
    const p = new sandbox.exports.Page()
    p.session = { panel: 2, inputAllowed: mode !== 'blocked', selecting: mode === 'selecting' }
    p.pageVisible = mode !== 'hidden'; p.composerHeight = 58
    p.composerOffset = 100; p.timelineOffset = 100
    p.getUIContext = () => { throw Error('inactive/disabled cleanup must not start a new layout animation') }
    p.changePanel(0)
    assert.equal(p.session.panel, 0); assert.equal(p.composerHeight, 58)
    assert.equal(p.timelineOffset, 0); assert.equal(p.composerOffset, 0)
  }

})
