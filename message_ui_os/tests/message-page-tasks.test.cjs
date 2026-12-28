const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const context = { exports: {} }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,
  '../src/main/ets/view/MessagePageTasks.ets'), 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, context)
const { MessagePageTasks } = context.exports
function deferred() { let resolve, reject; const promise = new Promise((a, b) => { resolve = a; reject = b }); return { promise, resolve, reject } }
test('current merge failure may toast and pop once', async () => {
  const page = new MessagePageTasks(); page.show(); const actions = []
  await page.run(async () => { throw Error('download failed') }, () => assert.fail('success'), () => actions.push('toast', 'pop'))
  assert.deepEqual(actions, ['toast', 'pop'])
})
test('a hidden merge page cannot pop a later page after its download fails', async () => {
  const page = new MessagePageTasks(); page.show(); const pending = deferred(); const actions = []
  const request = page.run(() => pending.promise, () => actions.push('complete'), () => actions.push('toast', 'pop'))
  page.hide(); pending.reject(Error('late merge failure')); await request
  assert.deepEqual(actions, [])
})
test('a late merge result cannot pop after hidden then shown again', async () => {
  const page = new MessagePageTasks(); page.show(); const pending = deferred(); const actions = []
  const request = page.run(() => pending.promise, () => actions.push('old-toast', 'old-pop'), () => actions.push('old-error'))
  page.hide(); page.show(); pending.resolve(); await request
  assert.deepEqual(actions, [])
})
test('a saved audio or file failure after leaving cannot toast on the next page', async () => {
  for (const kind of ['audio', 'file', 'link']) {
    const page = new MessagePageTasks(); page.show(); const pending = deferred(); const actions = []
    const request = page.run(() => pending.promise, () => actions.push(kind + '-complete'), () => actions.push(kind + '-toast'))
    page.hide(); pending.reject(Error('attachment unavailable')); await request
    assert.deepEqual(actions, [])
  }
})
test('a newer content action owns failure feedback while an earlier action is still pending', async () => {
  const page = new MessagePageTasks(); page.show(); const pending = deferred(); const actions = []
  const old = page.run(() => pending.promise, () => actions.push('old-complete'), () => actions.push('old-toast'))
  await page.run(async () => {}, () => actions.push('new-complete'), () => actions.push('new-toast'))
  pending.reject(Error('old failure')); await old
  assert.deepEqual(actions, ['new-complete'])
})
test('hidden pages do not begin platform work; a newly shown page may run normally', async () => {
  const page = new MessagePageTasks(); const actions = []
  await page.run(async () => actions.push('unexpected-platform'), () => actions.push('unexpected-complete'), () => {})
  page.show(); await page.run(async () => actions.push('platform'), () => actions.push('complete'), () => actions.push('error'))
  assert.deepEqual(actions, ['platform', 'complete'])
})

function pageMethod(file, name, globals = {}) {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages', file), 'utf8')
  let start = source.indexOf('  private async ' + name + '(')
  if (start < 0) start = source.indexOf('  private ' + name + '(')
  assert.ok(start >= 0)
  const end = source.indexOf('\n  }', start)
  const method = source.slice(start, end + 4).replace(/private\s+/, '')
  const sandbox = { exports: {}, $r: key => key, openSavedContent, ...globals }
  vm.runInNewContext(ts.transpileModule('class Page { ' + method + ' }; exports.method = Page.prototype.' + name,
    { compilerOptions: { target: 9, module: 1 } }).outputText, sandbox)
  return sandbox.exports.method
}
const savedContext = { exports: {}, require: () => ({}) }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,
  '../src/main/ets/view/SavedContent.ets'), 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, savedContext)
const openSavedContent = savedContext.exports.openSavedContent

test('actual MergeDetailPage load method suppresses pop after the page hides', async () => {
  const load = pageMethod('MergeDetailPage.ets', 'load'); const pending = deferred(); const actions = []
  const page = { model: { mergeFailed: true }, session: {}, pageTasks: new MessagePageTasks(),
    state: { loadMerge: () => pending.promise }, mergeError: () => actions.push('toast', 'pop') }
  page.pageTasks.show(); const request = load.call(page); page.pageTasks.hide(); pending.resolve(); await request
  assert.deepEqual(actions, [])
})
test('actual MergeDetailPage load method handles a current failure but ignores a replaced model', async () => {
  const load = pageMethod('MergeDetailPage.ets', 'load'); const pending = deferred(); const actions = []
  const page = { model: { mergeFailed: true }, session: {}, pageTasks: new MessagePageTasks(),
    state: { loadMerge: async () => {} }, mergeError: () => actions.push('toast', 'pop') }
  page.pageTasks.show(); await load.call(page); assert.deepEqual(actions, ['toast', 'pop'])
  actions.length = 0; page.state.loadMerge = () => pending.promise
  const request = load.call(page); page.model = { mergeFailed: true }; pending.resolve(); await request
  assert.deepEqual(actions, [])
})
test('actual SavedItemsPage content method drops a file failure after hiding', async () => {
  const open = pageMethod('SavedItemsPage.ets', 'openContent'); const pending = deferred(); const actions = []
  const page = { pageTasks: new MessagePageTasks(), contentFailed: false,
    state: { platform: { openFile: () => pending.promise } }, contentError: () => actions.push('toast'), stack: {} }
  page.pageTasks.show(); const request = open.call(page, { message: { message: { messageType: 6 } } })
  page.pageTasks.hide(); pending.reject(Error('late file error')); await request
  assert.deepEqual(actions, [])
})
test('actual MediaPreviewPage save method cannot toast after navigation hides the page', async () => {
  const save = pageMethod('MediaPreviewPage.ets', 'save'); const pending = deferred(); const actions = []
  const page = { pageTasks: new MessagePageTasks(), items: [{}], currentIndex: 0, saving: false,
    state: { saveMedia: () => pending.promise }, getUIContext: () => ({ getPromptAction: () => ({ showToast: () => actions.push('toast') }) }) }
  page.pageTasks.show(); const request = save.call(page); page.pageTasks.hide(); pending.resolve(true); await request
  assert.deepEqual(actions, [])
})

const tick = () => new Promise(resolve => setImmediate(resolve))
function savedRemoval(state) {
  let confirm
  const remove = pageMethod('SavedItemsPage.ets', 'remove', { AlertDialog: { show: options => { confirm = options.secondaryButton.action } } })
  const actions = []
  const page = { state, pageTasks: new MessagePageTasks(), contentFailed: false, contentError: () => actions.push('toast') }
  page.pageTasks.show()
  return { page, actions, run: item => { remove.call(page, item); confirm() } }
}
test('actual saved removal recovers a prior failed delete through a successful SDK reread', async () => {
  const item = { collection: { collectionId: 'saved' } }; let attempts = 0; let reads = 0
  const state = { saved: [item], savedFailed: false,
    removeCollection: async value => { assert.equal(value, item); if (++attempts === 1) { state.savedFailed = true; return false }
      state.saved = []; return true },
    loadCollections: async () => { reads++; state.savedFailed = false } }
  const fixture = savedRemoval(state)
  fixture.run(item); await tick(); assert.equal(state.savedFailed, true); assert.equal(reads, 0)
  fixture.run(item); await tick(); assert.equal(reads, 1); assert.equal(state.savedFailed, false); assert.equal(state.saved.length, 0)
})
test('actual saved removal cannot start a refresh after leaving the page', async () => {
  const pending = deferred(); let reads = 0
  const fixture = savedRemoval({ removeCollection: () => pending.promise, loadCollections: async () => { reads++ } })
  fixture.run({}); fixture.page.pageTasks.hide(); pending.resolve(true); await tick()
  assert.equal(reads, 0); assert.deepEqual(fixture.actions, [])
})
test('actual saved link action clears the preceding content failure when a new link opens', async () => {
  const open = pageMethod('SavedItemsPage.ets', 'openLink'); const actions = []
  const page = { pageTasks: new MessagePageTasks(), contentFailed: true,
    state: { openLink: async url => actions.push(url) }, contentError: () => actions.push('toast') }
  page.pageTasks.show(); open.call(page, 'https://example.com'); await tick()
  assert.equal(page.contentFailed, false); assert.deepEqual(actions, ['https://example.com'])
})
const attemptContext = { exports: {} }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,
  '../src/main/ets/state/ForwardAttempt.ets'), 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, attemptContext)
const { ForwardAttempt } = attemptContext.exports
const ForwardMode = { NewChat: 'new', Separate: 'separate', Merge: 'merge' }
const submit = pageMethod('ForwardSelectPage.ets', 'submit', {
  openLocatedChat: (stack, id) => stack.replacePathByName('chat', { conversationId: id }),
  ForwardMode, ForwardAttempt, RouteNames: { CHAT: 'chat' }, ChatRouteParams: class { constructor(conversationId) { this.conversationId = conversationId } }
})
function forwardPage(mode = ForwardMode.NewChat) {
  const actions = []; const page = {
    active: true, pageGeneration: 1, mode, attempts: new Map(), selected: [{ id: 'alice', friend: true, key: 'p2p:alice' }], submitting: false, failed: false,
    note: 'original note', messages: [{ id: 'first' }],
    session: { inputAllowed: true, endSelection: () => actions.push('selection-ended') },
    stack: { replacePathByName: (_, params) => actions.push(['replace', params.conversationId]), pop: () => actions.push('pop') },
    state: { startChat: async () => 'p2p:alice', forwardMessages: async () => true },
    getUIContext: () => ({ getPromptAction: () => ({ showToast: value => actions.push(['toast', value.message]) }) })
  }
  return { page, actions, hide: () => { page.active = false; page.pageGeneration++ } }
}
test('actual new-chat submit cannot replace a new page when startChat returns late', async () => {
  const f = forwardPage(); const pending = deferred(); f.page.state.startChat = () => pending.promise
  const request = submit.call(f.page); f.hide(); pending.resolve('p2p:alice'); await request
  assert.deepEqual(f.actions, [])
})
test('actual forward submit cannot begin sending after the target resolves on a hidden page', async () => {
  const f = forwardPage(ForwardMode.Separate); const pending = deferred(); let sends = 0
  f.page.state.startChat = () => pending.promise; f.page.state.forwardMessages = async () => { sends++; return true }
  const request = submit.call(f.page); f.hide(); pending.resolve('p2p:alice'); await request
  assert.equal(sends, 0); assert.deepEqual(f.actions, [])
})
test('actual already-started forward completes without popping the next page', async () => {
  const f = forwardPage(ForwardMode.Separate); const pending = deferred(); let sends = 0
  f.page.state.forwardMessages = () => { sends++; return pending.promise }
  const request = submit.call(f.page); await tick(); assert.equal(sends, 1)
  f.hide(); pending.resolve(true); await request
  assert.deepEqual(f.actions, [])
})
test('actual current submit preserves navigation and snapshots its selected input', async () => {
  const fresh = forwardPage(); await submit.call(fresh.page); assert.deepEqual(fresh.actions, ['pop', ['replace', 'p2p:alice']])
  const f = forwardPage(ForwardMode.Merge); const pending = deferred(); const calls = []
  f.page.state.startChat = async (id, friend) => { calls.push([id, friend]); return pending.promise }
  f.page.state.forwardMessages = async (_session, messages, id, mode, note) => { calls.push([messages.map(m => m.id).join(','), id, mode, note]); return true }
  const request = submit.call(f.page)
  f.page.selected = [{ id: 'bob', friend: false }]; f.page.mode = ForwardMode.Separate
  f.page.note = 'changed'; f.page.messages.push({ id: 'second' })
  pending.resolve('p2p:alice'); await request
  assert.deepEqual(calls, [['alice', true], ['first', 'p2p:alice', ForwardMode.Merge, 'original note']])
  assert.deepEqual(f.actions, [['toast', 'app.string.os_msg_forwarded'], 'selection-ended', 'pop']); assert.equal(f.page.submitting, false)
})
test('actual forward submit removes each successful target from the selected strip and keeps only failed targets', async () => {
  const f = forwardPage(ForwardMode.Separate)
  f.page.selected = [{ id: 'alice', friend: true, key: 'p2p:alice' }, { id: 'bob', friend: false, key: 'p2p:bob' }]
  const calls = []
  f.page.state.startChat = async (id) => `p2p:${id}`
  f.page.state.forwardMessages = async (_session, _messages, id) => { calls.push(id); if (id === 'p2p:bob') { throw Error('failed') } return true }
  await submit.call(f.page)
  assert.deepEqual(calls, ['p2p:alice', 'p2p:bob'])
  assert.deepEqual(Array.from(f.page.selected.map(target => target.id)), ['bob'])
  assert.equal(f.page.failed, true)
  assert.equal(f.page.submitting, false)
})
test('actual forward submit cannot resolve or send with no selected recipient or while submitting', async () => {
  for (const busy of [false, true]) {
    const f = forwardPage(ForwardMode.Merge); let starts = 0; let sends = 0
    if (busy) { f.page.submitting = true } else { f.page.selected = [] }
    f.page.state.startChat = async () => { starts++; return 'alice' }
    f.page.state.forwardMessages = async () => { sends++; return true }
    await submit.call(f.page)
    assert.equal(starts, 0); assert.equal(sends, 0); assert.deepEqual(f.actions, [])
  }
})

test('actual saved page shown callback rereads after a successful deletion completed while hidden', async () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/SavedItemsPage.ets'), 'utf8')
  const shownBody = source.match(/\.onShown\(\(\) => ([\s\S]*?)\)\s*\.onHidden/)[1]
  const sandbox = { exports: {} }
  const body = shownBody.startsWith('{') ? shownBody : '{ ' + shownBody + ' }'
  vm.runInNewContext(ts.transpileModule('exports.shown = function() ' + body,
    { compilerOptions: { target: 9, module: 1 } }).outputText, sandbox)
  const pending = deferred(); const item = { collection: { collectionId: 'saved' } }; let reads = 0
  const state = { saved: [item], savedFailed: true,
    removeCollection: async () => { const removed = await pending.promise; if (removed) state.saved = []; return removed },
    loadCollections: async () => { reads++; state.savedFailed = false } }
  const fixture = savedRemoval(state)
  fixture.run(item); fixture.page.pageTasks.hide(); pending.resolve(true); await tick()
  assert.equal(reads, 0); assert.equal(state.savedFailed, true)
  sandbox.exports.shown.call(fixture.page); await tick()
  assert.equal(reads, 1); assert.equal(state.savedFailed, false); assert.equal(state.saved.length, 0)
  assert.deepEqual(fixture.actions, [])
})
