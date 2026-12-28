const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), vm = require('node:vm'), path = require('node:path')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/logic/TimelinePosition.ets'), 'utf8')
const ctx = { exports: {} }; vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: 9, module: 1 } }).outputText, ctx)
const { TimelinePosition } = ctx.exports
test('entry requests latest after data arrives and stays following through size changes', () => {
 const p = new TimelinePosition(); p.reset(); p.messagesChanged('latest', false, 3)
 assert.equal(p.pendingLatest, true); p.complete(); p.viewportChanged(); assert.equal(p.pendingLatest, true)
})
test('appended receive follows only when already at bottom; own send always requests latest', () => {
 const p = new TimelinePosition(); p.reset(); p.messagesChanged('one', false, 1); p.complete()
 p.observeUserPosition(false); p.messagesChanged('two', false, 2); assert.equal(p.hasPending, false)
 p.messagesChanged('three', true, 3); assert.equal(p.pendingLatest, true); assert.equal(p.followingLatest, true)
})
test('search and reply targets override a pending bottom request', () => {
 const p = new TimelinePosition(); p.reset(); p.requestAnchor('found'); p.messagesChanged('latest', false, 3)
 p.viewportChanged(); assert.equal(p.pendingLatest, false); assert.equal(p.anchorId, 'found')
 p.complete(); p.viewportChanged(); assert.equal(p.hasPending, false)
})
test('prepend and send-state changes keep a reader at the same history position', () => {
 const p = new TimelinePosition(); p.reset(); p.messagesChanged('tail', false, 3); p.complete()
 p.observeUserPosition(false); p.messagesChanged('tail', true, 4)
 assert.equal(p.hasPending, false)
})
test('explicit send, return to bottom and a fresh route reset previous anchor state', () => {
 const p = new TimelinePosition(); p.reset('old'); p.complete(); p.requestLatest()
 assert.equal(p.anchorId, ''); assert.equal(p.pendingLatest, true)
 p.complete(); p.observeUserPosition(false); p.observeUserPosition(true); p.messagesChanged('new', false, 5)
 assert.equal(p.pendingLatest, true)
 p.reset('search'); assert.equal(p.followingLatest, false); assert.equal(p.anchorId, 'search')
 p.reset(); assert.equal(p.anchorId, ''); assert.equal(p.followingLatest, true)
})
test('deleting the last own message while reading history does not look like a new send', () => {
 const p = new TimelinePosition(); p.reset(); p.messagesChanged('last', true, 3); p.complete()
 p.observeUserPosition(false); p.messagesChanged('previous', true, 2)
 assert.equal(p.hasPending, false)
})
