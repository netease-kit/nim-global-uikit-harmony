const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const test = require('node:test')
const assert = require('node:assert/strict')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const context = { exports: {}, require: () => ({ OsEmojiCatalog: { fromToken: () => undefined } }) }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MessagePresentation.ets'), 'utf8'), {
  compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS }
}).outputText, context)
const ui = context.exports

test('bubble width leaves exact edge, avatar and receipt space without shortening outgoing text', () => {
  assert.equal(typeof ui.messageBubbleMaxWidth, 'function')
  assert.equal(ui.messageBubbleMaxWidth(402, false, false), 358)
  assert.equal(ui.messageBubbleMaxWidth(402, true, false), 322)
  assert.equal(ui.messageBubbleMaxWidth(402, true, true), 296)
  assert.equal(ui.messageBubbleMaxWidth(320, false, false), 276)
})

test('voice layout grows monotonically from 1 to 60 seconds and stays within the content width', () => {
  assert.equal(typeof ui.voiceContentWidth, 'function')
  const widths = Array.from({ length: 60 }, (_, index) => ui.voiceContentWidth(index + 1, 330))
  assert.equal(widths[0], 99)
  assert.equal(widths[59], 330)
  assert.ok(widths.every((width, index) => width <= 330 && (!index || width >= widths[index - 1])))
  assert.equal(ui.voiceContentWidth(0, 330), widths[0])
  assert.equal(ui.voiceContentWidth(1000, 330), widths[59])
  assert.equal(ui.voiceContentWidth(NaN, 330), widths[0])
  assert.equal(ui.voiceContentWidth(60, 180), 180)
  assert.equal(ui.voiceContentWidth(1, 180), 54)
})

test('outgoing image, voice and video bodies align to the bubble end; text, file and incoming stay at the start', () => {
  assert.equal(typeof ui.messageBodyAlignsEnd, 'function')
  assert.equal(ui.messageBodyAlignsEnd(true, 1), true)
  assert.equal(ui.messageBodyAlignsEnd(true, 2), true)
  assert.equal(ui.messageBodyAlignsEnd(true, 3), true)
  for (const type of [0, 4, 6, 12, 100]) { assert.equal(ui.messageBodyAlignsEnd(true, type), false) }
  for (const type of [0, 1, 2, 3, 6]) { assert.equal(ui.messageBodyAlignsEnd(false, type), false) }
})

test('media placeholder dimensions preserve portrait and landscape proportions inside bounded cards', () => {
  assert.equal(typeof ui.messageMediaSize, 'function')
  const regular = ui.messageMediaSize(800, 600, 358)
  assert.equal(regular.width, 200)
  assert.equal(regular.height, 150)
  const portrait = ui.messageMediaSize(200, 220, 330)
  assert.equal(portrait.width, 200)
  assert.equal(portrait.height, 220)
  const tall = ui.messageMediaSize(100, 1000, 330)
  assert.equal(tall.height, 280)
  assert.ok(Math.abs(tall.width - 28) < 0.0001)
  const narrow = ui.messageMediaSize(800, 600, 120)
  assert.equal(narrow.width, 120)
  assert.equal(narrow.height, 90)
  assert.equal(ui.messageMediaSize(0, 0, 330).height, 150)
})

test('receipt sector reflects only SDK read counts and handles zero or invalid totals', () => {
  assert.equal(typeof ui.receiptReadRatio, 'function')
  assert.equal(ui.receiptReadRatio(3, 7), 0.3)
  assert.equal(ui.receiptReadRatio(8, 0), 1)
  assert.equal(ui.receiptReadRatio(0, 0), 0)
  assert.equal(ui.receiptReadRatio(-1, 4), 0)
  assert.equal(ui.receiptReadRatio(NaN, 4), 0)
  assert.equal(typeof ui.receiptSectorPath, 'function')
  assert.equal(ui.receiptSectorPath(0), '')
  assert.match(ui.receiptSectorPath(0.25), /A 4 4 0 0 1/)
  assert.match(ui.receiptSectorPath(0.75), /A 4 4 0 1 1/)
})


test('thumbnail display falls back locally then remotely and ignores an obsolete async result', async () => {
  assert.equal(typeof ui.MessageMediaRequest, 'function')
  const request = new ui.MessageMediaRequest()
  const rendered = []
  let resolveOld
  let oldCalls = 0
  request.begin(['file://expired', 'file://second'], () => { oldCalls++; return new Promise(resolve => { resolveOld = resolve }) }, uri => rendered.push(uri))
  assert.equal(rendered.at(-1), 'file://expired')
  assert.equal(oldCalls, 0, 'a valid local candidate avoids the remote request')
  await request.failed('file://expired')
  assert.equal(rendered.at(-1), 'file://second')
  const pending = request.failed('file://second')
  assert.equal(oldCalls, 1)
  await request.begin([], async () => 'https://new-thumb', uri => rendered.push(uri))
  await Promise.resolve()
  await Promise.resolve()
  assert.equal(rendered.at(-1), 'https://new-thumb')
  resolveOld('https://old-thumb')
  await pending
  assert.equal(rendered.at(-1), 'https://new-thumb')
  await request.failed('file://expired')
  assert.equal(rendered.at(-1), 'https://new-thumb', 'late errors from an old image are ignored')
  await request.failed('https://new-thumb')
  assert.equal(rendered.at(-1), '', 'failed remote thumbnails show a stable placeholder')
})

test('unmounted thumbnail drops in-flight results and errors become placeholder state', async () => {
  assert.equal(typeof ui.MessageMediaRequest, 'function')
  const request = new ui.MessageMediaRequest()
  const rendered = []
  let resolve
  request.begin([], () => new Promise(done => { resolve = done }), uri => rendered.push(uri))
  request.cancel()
  resolve('https://late-thumb')
  await Promise.resolve()
  await Promise.resolve()
  assert.deepEqual(rendered, [''])
  request.begin([], async () => { throw new Error('offline') }, uri => rendered.push(uri))
  await Promise.resolve()
  await Promise.resolve()
  assert.equal(rendered.at(-1), '')
})


test('receipt sector coordinates convert vp into physical path pixels at device density', () => {
  assert.match(ui.receiptSectorPath(0.25, 3), /^M 24 24 L 24 12 A 12 12/)
})

test('only a real peer-read flag or valid all-read group counts produces the green check', () => {
  assert.equal(typeof ui.receiptIsRead, 'function')
  assert.equal(ui.receiptIsRead(false, false), false)
  assert.equal(ui.receiptIsRead(false, true), true)
  assert.equal(ui.receiptIsRead(true, true), false, 'P2P flag cannot complete a group receipt')
  for (const [read, unread] of [[undefined, undefined], [0, 0], [0, 8], [3, 5], [-1, 0], [NaN, 0], [1, NaN], [Infinity, 0], [1, -1]]) {
    assert.equal(ui.receiptIsRead(true, false, read, unread), false)
  }
  assert.equal(ui.receiptIsRead(true, false, 8, 0), true)
})


test('receipt ring uses a closed 12vp vector circle at every pixel density', () => {
  assert.equal(typeof ui.receiptRingPath, 'function')
  assert.equal(ui.receiptRingPath(1), 'M 8 2.5 A 5.5 5.5 0 1 1 8 13.5 A 5.5 5.5 0 1 1 8 2.5 Z')
  assert.equal(ui.receiptRingPath(3), 'M 24 7.5 A 16.5 16.5 0 1 1 24 40.5 A 16.5 16.5 0 1 1 24 7.5 Z')
})

test('voice timestamps remain within the agreed one-to-sixty-second display range', () => {
  assert.equal(typeof ui.voiceDurationText, 'function')
  assert.equal(ui.voiceDurationText(0), '0:01')
  assert.equal(ui.voiceDurationText(1), '0:01')
  assert.equal(ui.voiceDurationText(59), '0:59')
  assert.equal(ui.voiceDurationText(60), '1:00')
  assert.equal(ui.voiceDurationText(61), '1:00')
  assert.equal(ui.voiceDurationText(NaN), '0:01')
})

test('a selected message can reuse its displayed thumbnail URI immediately and the cache is bounded', () => {
  assert.equal(typeof ui.MessageThumbnailCache, 'function')
  const cache = new ui.MessageThumbnailCache(2)
  cache.put('photo:200', 'https://thumbnail-one')
  assert.equal(cache.get('photo:200'), 'https://thumbnail-one')
  cache.put('video:200', 'https://cover-two')
  cache.put('quote:28', 'https://thumbnail-three')
  assert.equal(cache.get('photo:200'), '')
  assert.equal(cache.get('video:200'), 'https://cover-two')
  cache.remove('video:200', 'https://obsolete')
  assert.equal(cache.get('video:200'), 'https://cover-two', 'late image errors cannot erase another URI')
  cache.remove('video:200', 'https://cover-two')
  assert.equal(cache.get('video:200'), '')
})

test('preview fallback exposes real loading and drops stale completion after disposal', async () => {
  const request = new ui.MessageMediaRequest()
  const loading = []
  let complete
  const pending = request.begin([], () => new Promise(resolve => { complete = resolve }), () => {}, value => loading.push(value))
  assert.equal(loading.at(-1), true)
  request.cancel()
  const before = loading.length
  complete('file://resolved-after-dispose')
  await pending
  assert.equal(loading.length, before, 'disposed resource views must not receive a completion')
})

test('a late local media error after disposal cannot start a fallback download', async () => {
  const request = new ui.MessageMediaRequest()
  let downloads = 0
  const rendered = []
  await request.begin(['file://local'], async () => { downloads++; return 'file://downloaded' }, uri => rendered.push(uri))
  request.cancel()
  await request.failed('file://local')
  assert.equal(downloads, 0, 'a disposed preview must not initiate a download')
  assert.deepEqual(rendered, ['file://local'])
  await request.begin(['file://next'], async () => { downloads++; return 'file://next-downloaded' }, uri => rendered.push(uri))
  await request.failed('file://next')
  assert.equal(downloads, 1, 'a new preview can still fall back normally')
  assert.equal(rendered.at(-1), 'file://next-downloaded')
})

test('voice playback ratio comes from native milliseconds and clamps invalid or pending duration', () => {
  assert.equal(typeof ui.voicePlaybackRatio, 'function')
  assert.equal(ui.voicePlaybackRatio(1500, 4000), 0.375)
  assert.equal(ui.voicePlaybackRatio(0, 0), 0)
  assert.equal(ui.voicePlaybackRatio(-1, 4000), 0)
  assert.equal(ui.voicePlaybackRatio(5000, 4000), 1)
  assert.equal(ui.voicePlaybackRatio(NaN, 4000), 0)
})

test('voice playhead moves from logical start to end inside its measured waveform', () => {
  assert.equal(typeof ui.voicePlayheadX, 'function')
  assert.equal(ui.voicePlayheadX(0, 200, false), 0)
  assert.equal(ui.voicePlayheadX(1, 200, false), 199)
  assert.equal(ui.voicePlayheadX(0, 200, true), 199)
  assert.equal(ui.voicePlayheadX(1, 200, true), 0)
  assert.equal(ui.voicePlayheadX(0.25, 201, false), 50)
  assert.equal(ui.voicePlayheadX(0.25, 201, true), 150)
  assert.equal(ui.voicePlayheadX(1, 0, true), 0)
})

test('voice playback clock shows actual elapsed time including zero while total duration keeps its own bounds', () => {
  assert.equal(typeof ui.voicePlaybackTime, 'function')
  assert.equal(ui.voicePlaybackTime(0), '0:00')
  assert.equal(ui.voicePlaybackTime(1999), '0:01')
  assert.equal(ui.voicePlaybackTime(60000), '1:00')
  assert.equal(ui.voicePlaybackTime(NaN), '0:00')
  assert.equal(ui.voiceDurationText(0), '0:01')
})

test('an undecodable SDK thumbnail falls back to the original image without another SDK request', async () => {
  const request = new ui.MessageMediaRequest()
  const rendered = []
  let sdkCalls = 0
  await request.begin([], async () => { sdkCalls++; return 'https://cdn/thumb' }, uri => rendered.push(uri), () => {}, ['https://cdn/original'])
  await request.failed('https://cdn/thumb')
  assert.equal(rendered.at(-1), 'https://cdn/original')
  assert.equal(sdkCalls, 1)
  await request.failed('https://cdn/thumb')
  assert.equal(rendered.at(-1), 'https://cdn/original', 'a late thumbnail failure cannot erase the fallback')
  await request.failed('https://cdn/original')
  assert.equal(rendered.at(-1), '')
})

test('thumbnail URL resolution failure still tries the real fallback and disposal suppresses late failure', async () => {
  const request = new ui.MessageMediaRequest()
  const rendered = []
  await request.begin([], async () => { throw new Error('thumbnail unavailable') }, uri => rendered.push(uri), () => {}, ['https://cdn/original'])
  assert.equal(rendered.at(-1), 'https://cdn/original')
  request.cancel()
  await request.failed('https://cdn/original')
  assert.equal(rendered.at(-1), 'https://cdn/original')
})
