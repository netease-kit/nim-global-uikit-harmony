const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function compile(source, globals = {}) {
  const scope = { exports: {}, ...globals }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, scope)
  return scope.exports
}
test('fullscreen preview resolves an independent poster instead of displaying the square list cover', async () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MediaPreviewPage.ets'), 'utf8')
  const begin = source.indexOf('  private resolvePreview()')
  const end = source.indexOf('  @Builder', begin)
  const model = { message: { messageType: 3 }, file: { url: 'https://qa/video' }, videoCoverUri: 'square-list-cover' }
  const page = compile(`export class Page { ${source.slice(begin, end)} }`, {
    localMediaDisplayUri: () => '', videoPreviewPoster: async item => {
      assert.equal(item, model); return 'proportional-poster'
    }, MessageState: { shared: { platform: {} } }
  }).Page
  const p = new page()
  Object.assign(p, { model, getUIContext: () => ({ getHostContext: () => ({ cacheDir: '/cache' }) }),
    mediaRequest: { begin() {} }, posterRequest: { async begin(candidates, load, publish) { publish(await load()) } } })
  p.resolvePreview()
  for (let i = 0; i < 8; i++) await Promise.resolve()
  assert.equal(p.posterUri, 'proportional-poster')
  assert.equal(model.videoCoverUri, 'square-list-cover')
})
test('the actual native Video builder consumes the fullscreen poster field', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MediaPreviewPage.ets'), 'utf8')
  const begin = source.indexOf('  private video(uri: string)')
  const end = source.indexOf('  @Builder', begin)
  function render(method) {
    let params
    const native = {}
    for (const modifier of ['width','height','autoPlay','controls','objectFit','onError']) native[modifier] = () => native
    const Page = compile(`export class Page { ${method} }`, { MediaPreviewVideo: value => { params = value; return native }, ImageFit: { Contain: 0 } }).Page
    const p = new Page()
    Object.assign(p, { model: { videoCoverUri: 'square-list-cover' }, posterUri: 'proportional-poster', controller: {}, mediaRequest: {} })
    p.video('video-source')
    return params
  }
  const method = source.slice(begin, end)
  assert.equal(render(method).previewUri, 'proportional-poster')
  assert.equal(render(method).uri, 'video-source')
  const oldBinding = method.replace('previewUri: this.posterUri', 'previewUri: this.model.videoCoverUri')
  assert.notEqual(render(oldBinding).previewUri, 'proportional-poster', 'the regression must detect the old square-cover binding')
})
test('the list video renderer resolves its own proportional frame instead of returning the square model cover', async () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MessageMedia.ets'), 'utf8')
  const begin = source.indexOf('  refresh()')
  const end = source.indexOf('  @Builder', begin)
  const model = { message: { messageType: 3, messageClientId: 'qa', attachment: {} }, file: { url: 'https://qa/video' }, videoCoverUri: 'square-list-cover' }
  const Page = compile(`export class Page { ${source.slice(begin, end)} }`, {
    localMediaDisplayUri: () => '', localVideoThumbnail: async () => '',
    videoFrameFallbackUrl: () => 'fallback-frame', MessageThumbnailCache: { shared: { get: () => '' } },
    videoPoster: async (item, cache, width, height) => {
      assert.equal(item, model); assert.equal(cache, '/cache'); assert.equal(width, 390); assert.equal(height, 840)
      return 'proportional-list-cover'
    }, ChatCore: { sdk: {} }
  }).Page
  const p = new Page()
  Object.assign(p, { model, mediaWidth: 130, mediaHeight: 280,
    getUIContext: () => ({ vp2px: value => value * 3, getHostContext: () => ({ cacheDir: '/cache' }) }),
    request: { async begin(candidates, load, publish) { publish(await load()) } } })
  p.refresh()
  for (let i = 0; i < 10; i++) await Promise.resolve()
  assert.equal(p.displayUri, 'proportional-list-cover')
  assert.equal(model.videoCoverUri, 'square-list-cover')
})

function poster(local = '', failed = false) {
  const calls = [], attachment = Object.freeze({ width: 890, height: 1920, url: 'https://qa/video' })
  const model = Object.freeze({ message: Object.freeze({ messageClientId: 'qa', attachment }), file: attachment,
    localMediaUri: '/cache/video.mp4', videoCoverUri: 'square-list-cover' })
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/VideoPoster.ets'), 'utf8')
  const exports = compile(source, { require: name => {
    if (name.includes('chat_core_os')) return { ChatCore: { sdk: { storageUtil: {
      getVideoCoverUrl: async (item, size) => { calls.push(['remote', item, size]); if (failed) throw Error('service'); return { url: 'proportional-cover' } }
    } } } }
    if (name.includes('MediaDisplaySource')) return { localVideoThumbnail: async (...args) => { calls.push(['local', ...args]); return local },
      videoFrameFallbackUrl: url => url + '?vframe=1' }
    if (name.includes('MessagePresentation')) return { MessageMediaSize: class { constructor(width, height) { this.width = width; this.height = height } } }
    throw Error('Unexpected runtime dependency ' + name)
  } })
  return { ...exports, calls, model, attachment }
}
test('poster dimensions preserve portrait, landscape and square ratios without enlarging small frames', () => {
  const h = poster()
  for (const [width, height, expectedWidth, expectedHeight] of [[890,1920,445,960],[1920,1080,960,540],[240,240,240,240]]) {
    const size = h.videoPreviewCoverSize(width, height)
    assert.equal(size.width, expectedWidth); assert.equal(size.height, expectedHeight)
  }
  for (const [width, height] of [[0,1920],[NaN,1920],[890,-1],[Infinity,100]]) {
    const size = h.videoPreviewCoverSize(width, height)
    assert.equal(size.width, 0); assert.equal(size.height, 0)
  }
})
test('an accessible local frame is preferred and does not request a remote square cover', async () => {
  const h = poster('local-proportional-cover')
  assert.equal(await h.videoPreviewPoster(h.model, '/cache'), 'local-proportional-cover')
  assert.deepEqual(h.calls[0].slice(-2), [445,960])
  assert.equal(h.calls.some(call => call[0] === 'remote'), false)
})
test('remote cover receives the exact SDK attachment reference with proportional dimensions', async () => {
  const h = poster()
  assert.equal(await h.videoPreviewPoster(h.model, '/cache'), 'proportional-cover')
  const call = h.calls.find(call => call[0] === 'remote')
  assert.equal(call[1], h.attachment); assert.equal(call[2].width, 445); assert.equal(call[2].height, 960)
  assert.equal(h.model.videoCoverUri, 'square-list-cover')
})
test('a failed poster service keeps the existing remote-first-frame fallback', async () => {
  const h = poster('', true)
  assert.equal(await h.videoPreviewPoster(h.model, '/cache'), 'https://qa/video?vframe=1')
})
