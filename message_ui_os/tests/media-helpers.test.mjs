import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import vm from 'node:vm'
import ts from '/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js'
const source = path.resolve(new URL('../src/main/ets/media/MediaHelpers.ets', import.meta.url).pathname)
const module = { exports: {} }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(source, 'utf8'), { compilerOptions: { module: 1, target: 7 } }).outputText,
  { exports: module.exports, module, require: () => { throw new Error('unexpected require') } })
const { isRemoteMediaSource, mediaExtension, elapsedSeconds } = module.exports

test('remote media source detection excludes local paths and picker URIs', () => {
  assert.equal(isRemoteMediaSource('https://cdn.example/a.jpg?token=1'), true)
  assert.equal(isRemoteMediaSource('http://cdn.example/a.mp4'), true)
  assert.equal(isRemoteMediaSource('/data/storage/el2/base/cache/a.jpg'), false)
  assert.equal(isRemoteMediaSource('datashare:///media/1'), false)
})

test('media extension strips query and falls back safely', () => {
  assert.equal(mediaExtension('https://cdn.example/a.JPEG?x=1', 'bin'), 'jpeg')
  assert.equal(mediaExtension('datashare:///media/1', 'jpg'), 'jpg')
  assert.equal(mediaExtension('/tmp/no-extension', 'm4a'), 'm4a')
  assert.equal(mediaExtension('/tmp/bad name.?x', 'mp4'), 'mp4')
})

test('elapsed recording seconds is monotonic and whole seconds', () => {
  assert.equal(elapsedSeconds(1000, 1000), 0)
  assert.equal(elapsedSeconds(1000, 2999), 1)
  assert.equal(elapsedSeconds(1000, 5000), 4)
  assert.equal(elapsedSeconds(2000, 1000), 0)
})
