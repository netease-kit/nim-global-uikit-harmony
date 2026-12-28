const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/SharedFilesPage.ets'), 'utf8')
const taskContext = { exports: {} }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,
  '../src/main/ets/view/MessagePageTasks.ets'), 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, taskContext)
const { MessagePageTasks } = taskContext.exports
function actualMethod(name) {
  let start = source.indexOf('  private async ' + name + '(')
  if (start < 0) start = source.indexOf('  private ' + name + '(')
  assert.ok(start >= 0, 'SharedFilesPage must expose its existing native share hook through a page action')
  const method = source.slice(start, source.indexOf('\n  }', start) + 4).replace(/private\s+/, '')
  const sandbox = { exports: {}, $r: key => key }
  vm.runInNewContext(ts.transpileModule('class Page { ' + method + ' }; exports.method = Page.prototype.' + name,
    { compilerOptions: { target: 9, module: 1 } }).outputText, sandbox)
  return sandbox.exports.method
}
const actualShare = () => actualMethod('share')
function deferred() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b }); return { promise, resolve, reject } }
function fixture(platform) {
  const feedback = []; const page = { state: { platform }, pageTasks: new MessagePageTasks(), sharing: false,
    getUIContext: () => ({ getPromptAction: () => ({ showToast: value => feedback.push(value.message) }) }) }
  page.pageTasks.show()
  return { page, feedback }
}
test('shared-file page passes the original Model to the native share hook without previewing', async () => {
  const share = actualShare(); const model = { message: { messageClientId: 'original' } }; const calls = []
  const f = fixture({ shareFile: async value => calls.push(value), openFile: async () => assert.fail('preview must not open') })
  await share.call(f.page, model)
  assert.equal(calls.length, 1); assert.equal(calls[0], model); assert.equal(f.page.sharing, false); assert.deepEqual(f.feedback, [])
})
test('shared-file page reports current native failure or a missing hook and allows retry', async () => {
  const share = actualShare()
  for (const platform of [{ shareFile: async () => { throw Error('unavailable') } }, {}]) {
    const f = fixture(platform); await share.call(f.page, {})
    assert.deepEqual(f.feedback, ['app.string.os_msg_action_failed']); assert.equal(f.page.sharing, false)
    let calls = 0; platform.shareFile = async () => { calls++ }; await share.call(f.page, {})
    assert.equal(calls, 1)
  }
})
test('shared-file page does not invoke sharing twice while the first system panel is pending', async () => {
  const share = actualShare(); const pending = deferred(); let calls = 0
  const f = fixture({ shareFile: () => { calls++; return pending.promise } })
  const request = share.call(f.page, {}); await share.call(f.page, {})
  assert.equal(calls, 1); assert.equal(f.page.sharing, true)
  pending.resolve(); await request; assert.equal(f.page.sharing, false)
})
test('shared-file page discards failure feedback after leaving while preserving the native task', async () => {
  const share = actualShare(); const pending = deferred(); let calls = 0
  const f = fixture({ shareFile: () => { calls++; return pending.promise } })
  const request = share.call(f.page, {}); f.page.pageTasks.hide(); pending.reject(Error('late'))
  await request; assert.equal(calls, 1); assert.deepEqual(f.feedback, [])
})
test('a hidden shared-file page does not start a native share operation', async () => {
  const share = actualShare(); let calls = 0
  const f = fixture({ shareFile: async () => { calls++ } }); f.page.pageTasks.hide()
  await share.call(f.page, {}); assert.equal(calls, 0); assert.equal(f.page.sharing, false)
})
test('API17 shared-file preview regions and share Button are siblings without a card click handler', () => {
  assert.match(source, /Button\(\{ type: ButtonType\.Circle \}\)\s*\{\s*OsIcon\(\{ source: \$r\('app\.media\.os_share'\)/)
  assert.match(source, /accessibilityText\(\$r\('app\.string\.os_msg_share'\)\)/)
  assert.match(source, /enabled\(!this\.sharing && this\.state\.platform\.shareFile !== undefined\)/)
  assert.doesNotMatch(source, /stopPropagation|TouchEvent|ClickEvent/)
  assert.match(source, /onClick\(\(\) => this\.share\(model\)\)/)
  assert.equal((source.match(/onClick\(\(\) => this\.preview\(model\)\)/g) || []).length, 2)
  assert.match(source, /backgroundColor\(\$r\('app\.color\.os_surface'\)\)\s*\.gesture\(LongPressGesture/)
  const rowStart = source.indexOf('Row({ space: 12 }) {')
  const siblingRegion = source.slice(rowStart, source.indexOf('Row() {', rowStart))
  assert.match(siblingRegion, /Row\(\{ space: 12 \}\) \{\s*Row\(\{ space: 12 \}\) \{/)
  assert.match(siblingRegion, /layoutWeight\(1\)\.onClick\(\(\) => this\.preview\(model\)\)\s*Button/)

  assert.match(source, /this\.state\.openFile\(model\)/)
  assert.match(source, /LongPressGesture[\s\S]*this\.locateTarget = model/)
  assert.match(source, /onShown\(\(\) => \{ this\.pageTasks\.show\(\); this\.sharing = false \}\)/)
  assert.match(source, /onHidden\(\(\) => this\.pageTasks\.hide\(\)\)/)
  assert.match(source, /onDisAppear\(\(\) => this\.pageTasks\.hide\(\)\)/)
})

test('actual preview action preserves the original Model and existing failure feedback', async () => {
  const preview = actualMethod('preview'); const model = { message: { messageClientId: 'original' } }
  const calls = []; const feedback = []
  const page = { state: { openFile: async value => calls.push(value) },
    getUIContext: () => ({ getPromptAction: () => ({ showToast: value => feedback.push(value.message) }) }) }
  preview.call(page, model); await new Promise(resolve => setImmediate(resolve))
  assert.equal(calls[0], model)
  page.state.openFile = async () => { throw Error('preview failed') }
  preview.call(page, model); await new Promise(resolve => setImmediate(resolve))
  assert.deepEqual(feedback, ['app.string.os_msg_action_failed'])
})
