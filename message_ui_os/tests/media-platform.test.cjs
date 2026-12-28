const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js')

function setup() {
  const data = new Map([['picker://photo', 32], ['picker://file', 24]])
  const opened = new Map(), calls = [], timers = new Map()
  let fd = 0, timer = 0, permissions = true, recorderFailure = false, permissionWait
  let imageUri = 'picker://photo', cameraUri = 'picker://photo', selectedType = 1, cameraType = 1, assetFailure = false
  let recorderPrepareWait, downloadWait, creationAccepted = true, amplitude = 0, amplitudeWait
  let pickedUris, pickerWait, account = 'self'; const assetTypes = new Map(), assetFailures = new Set()
  const fakefs = {
    OpenMode: { CREATE: 1, READ_WRITE: 2, READ_ONLY: 4, TRUNC: 8 },
    accessSync: uri => data.has(uri), access: async uri => data.has(uri),
    statSync: uri => { if (!data.has(uri)) throw Error('missing file'); return { size: data.get(uri) } },
    openSync: (uri, mode) => {
      if (uri.startsWith('http')) throw Error('Cannot open remote URL')
      if (!data.has(uri) && !(mode & 1)) throw Error('missing ' + uri)
      if (!data.has(uri)) data.set(uri, 8)
      const file = { fd: ++fd, name: uri === 'picker://file' ? 'report.pdf' : 'photo.png' }
      opened.set(file.fd, uri); calls.push(['open', uri]); return file
    },
    open: async (uri, mode) => fakefs.openSync(uri, mode),
    closeSync: value => { calls.push(['close', value]); opened.delete(value) },
    close: async value => { fakefs.closeSync(typeof value === 'number' ? value : value.fd) },
    copyFile: async (source, dest) => { if (!opened.has(source)) throw Error('bad fd'); data.set(dest, data.get(opened.get(source))); calls.push(['copy', opened.get(source), dest]) },
    unlink: async uri => { data.delete(uri); calls.push(['unlink', uri]) },
    readSync: () => 0, writeSync: () => 0
  }
  const create = type => async (...args) => { calls.push(['creator', type, ...args]); return { messageType: type, attachment: { path: args[0] } } }
  const sdk = { loginService: { getLoginUser: () => account }, messageCreator: { createImageMessage: create(1), createVideoMessage: create(3), createFileMessage: create(6), createAudioMessage: create(2), createLocationMessage: () => ({}) },
    storageService: { downloadAttachment: async (params, progress) => { calls.push(['download', params]); if (downloadWait) await downloadWait; progress(.5); const uri = '/cache/download.mp4'; data.set(uri, 50); return uri } } }
  const state = { sendPrepared: async (_session, message) => { calls.push(['send', message]); return true },
    createImageMessage: sdk.messageCreator.createImageMessage, createVideoMessage: sdk.messageCreator.createVideoMessage,
    createFileMessage: sdk.messageCreator.createFileMessage, createAudioMessage: sdk.messageCreator.createAudioMessage }
  const fakeMedia = {
    CodecMimeType: { AUDIO_AAC: 'audio/aac' }, ContainerFormatType: { CFT_MPEG_4A: 'm4a' }, AudioSourceType: { AUDIO_SOURCE_TYPE_MIC: 1 },
    createAVMetadataExtractor: async () => ({ fetchMetadata: async () => ({ duration: '1450', videoWidth: '640', videoHeight: '480' }), release: async () => calls.push(['extractor-release']) }),
    createAVRecorder: async () => {
      calls.push(['recorder-create'])
      const recorder = { state: 'idle', on: () => {},
        prepare: async () => { if (recorderPrepareWait) await recorderPrepareWait; if (recorderFailure) throw Error('prepare failed'); recorder.state = 'prepared' },
        start: async () => { calls.push(['record-start']); recorder.state = 'started' },
        stop: async () => { calls.push(['record-stop']); recorder.state = 'stopped' },
        getAudioCapturerMaxAmplitude: async () => { calls.push(['amplitude']); return amplitudeWait ? await amplitudeWait : amplitude },
        reset: async () => {}, release: async () => { calls.push(['recorder-release']); recorder.state = 'released' } }
      return recorder
    },
    createAVPlayer: async () => {
      const listeners = {}, player = { state: 'idle', on: (name, fn) => { listeners[name] = fn }, off: () => {},
        prepare: async () => { player.state = 'prepared'; listeners.stateChange?.('prepared') },
        play: async () => { player.state = 'playing'; listeners.stateChange?.('playing') },
        release: async () => { calls.push(['player-release']); player.state = 'released' },
        emit: (name, value) => listeners[name]?.(value) }
      Object.defineProperty(player, 'fdSrc', { set: value => { player.source = value; queueMicrotask(() => { player.state = 'initialized'; listeners.stateChange?.('initialized') }) } })
      Object.defineProperty(player, 'url', { set: value => { player.source = value; queueMicrotask(() => { player.state = 'initialized'; listeners.stateChange?.('initialized') }) } })
      calls.push(['player-create', player]); return player
    }
  }
  const photo = { PhotoViewMIMETypes: { IMAGE_TYPE: 1, VIDEO_TYPE: 2, IMAGE_VIDEO_TYPE: 3 }, PhotoType: { IMAGE: 1, VIDEO: 2 }, PhotoKeys: { URI: 'uri', PHOTO_TYPE: 'media_type' }, PhotoSelectOptions: class {},
    PhotoViewPicker: class { async select(options) { calls.push(['pick-image', options]); if (pickerWait) await pickerWait; return { photoUris: pickedUris ?? (imageUri ? [imageUri] : []) } } },
    getPhotoAccessHelper: () => ({ getAssets: async options => { calls.push(['asset-query', options]); return { getFirstObject: async () => { if (assetFailure || assetFailures.has(options.predicates.value)) throw Error('metadata unavailable'); return { photoType: assetTypes.get(options.predicates.value) ?? selectedType } }, close: () => calls.push(['asset-close']) } }, showAssetsCreationDialog: async (uris, configs) => { calls.push(['asset-dialog', uris, configs]); if (!creationAccepted) return []; data.set('file://media/Photo/new', 0); return ['file://media/Photo/new'] }, createAsset: async (type, ext) => { calls.push(['asset', type, ext]); data.set('album://new', 0); return 'album://new' }, release: async () => calls.push(['photo-release']) }) }
  const context = { cacheDir: '/cache', startAbility: async want => calls.push(['ability', want]), openLink: async url => calls.push(['link', url]) }
  const stubs = {
    '@ohos.file.picker': { default: { DocumentSelectOptions: class {}, DocumentViewPicker: class { select(options) { calls.push(['pick-file', options]); return Promise.resolve(['picker://file']) } } } },
    '@ohos.file.hash': { default: { hash: async () => '00000000000000000000000000000000' } },
    '@kit.MediaLibraryKit': { photoAccessHelper: photo },
    '@kit.AbilityKit': { abilityAccessCtrl: { createAtManager: () => ({ requestPermissionsFromUser: async (_context, requested) => { calls.push(['permission', requested]); if (permissionWait) await permissionWait; return { authResults: requested.map(() => permissions ? 0 : -1) } } }) }, wantConstant: { Flags: { FLAG_AUTH_READ_URI_PERMISSION: 1 } } },
    '@kit.MapKit': { sceneMap: { chooseLocation: async () => ({ location: { latitude: 1, longitude: 2 }, address: 'Place' }) } },
    '@kit.MediaKit': { media: fakeMedia },
    '@kit.CameraKit': { camera: { CameraPosition: { CAMERA_POSITION_BACK: 0 } }, cameraPicker: { PickerMediaType: { PHOTO: 1, VIDEO: 2 }, pick: async (_context, types) => { calls.push(['capture-types', types]); return { resultCode: cameraUri ? 0 : -1, resultUri: cameraUri, mediaType: cameraType } } } },
    '@kit.ImageKit': { image: { createImageSource: () => ({ getImageInfo: async () => ({ size: { width: 800, height: 600 } }), release: async () => calls.push(['image-release']) }) } },
    '@ohos.file.fs': { default: fakefs }, '@kit.PreviewKit': { filePreview: { openPreview: async (_context, info) => calls.push(['preview', info]) } },
    '@kit.CoreFileKit': { fileUri: { getUriFromPath: uri => 'file://app' + uri } },
    '@kit.ShareKit': { systemShare: { SharedData: class { constructor(records) { this.records = records } }, ShareController: class { constructor(data) { this.data = data } async show() { calls.push(['share', this.data]) } } } },
    '@kit.ArkData': { dataSharePredicates: { DataSharePredicates: class { equalTo(key, value) { this.key = key; this.value = value } } }, uniformTypeDescriptor: { UniformDataType: { FILE: 'general.file' } } },
    '@nimkit-overseas/chat_core_os': { ChatCore: { sdk } }, '@nimsdk/base': {}
  }
  const cache = new Map()
  function load(filename) {
    if (cache.has(filename)) return cache.get(filename)
    const c = { exports: {}, require: name => {
      if (stubs[name]) return stubs[name]
      if (name.endsWith('MediaHelpers')) return load(path.join(path.dirname(filename), 'MediaHelpers.ets'))
      if (name.endsWith('VoiceWaveform')) return { VoiceWaveform: { block: async()=>{}, clear(){}, request:()=>()=>{}, remember:async(_ctx,p,d,peaks)=>calls.push(['waveform-remember',p,d,peaks]) } }
      if (name.endsWith('RecordingLevel')) return load(path.join(path.dirname(filename), 'RecordingLevel.ets'))
      if (name.startsWith('../')) return {}
      throw Error('Unexpected import: ' + name)
    }, console, Date, Error, Promise, setTimeout: fn => { const id = ++timer; timers.set(id, fn); return id }, clearTimeout: id => timers.delete(id),
    setInterval: fn => { const id = ++timer; timers.set(id, fn); return id }, clearInterval: id => timers.delete(id) }
    vm.runInNewContext(ts.transpileModule(fs.readFileSync(filename, 'utf8'), { compilerOptions: { module: 1, target: 7 } }).outputText, c)
    cache.set(filename, c.exports); return c.exports
  }
  const { MessagePlatform } = load(path.join(__dirname, '../src/main/ets/media/MessagePlatform.ets'))
  const session = { conversationId: 'c', inputAllowed: true, recordingHeld: true, recordingSeconds: 0 }
  const model = (uri = 'https://cdn.example/video.mp4') => ({ message: { messageClientId: 'm', messageType: 3, attachment: { url: uri, ext: 'mp4' } }, mediaUri: uri, file: { url: uri, ext: 'mp4' }, playing: false, transferProgress: 0, localMediaUri: '' })
  return { MessagePlatform, hooks: MessagePlatform.create(context, state), context, state, session, model, calls, data, opened, timers,
    selectBatch: types => { pickedUris = types.map((type, i) => { const uri = 'picker://batch/' + i; data.set(uri, 32); assetTypes.set(uri, type); return uri }); return pickedUris },
    holdPicker: value => { pickerWait = value }, setAccount: value => { account = value }, failAssetUri: uri => assetFailures.add(uri),
    selectMedia: type => { selectedType = type }, captureMedia: type => { cameraType = type }, cancelPicker: () => { imageUri = ''; cameraUri = '' }, failAsset: () => { assetFailure = true },
    deny: () => { permissions = false }, cancelCreation: () => { creationAccepted = false }, failRecorder: () => { recorderFailure = true },
    setAmplitude: value => { amplitude = value }, holdAmplitude: value => { amplitudeWait = value },
    holdPermission: value => { permissionWait = value }, holdPrepare: value => { recorderPrepareWait = value }, holdDownload: value => { downloadWait = value } }
}

test('file picker selects one file and copies URI before native SDK creation', async () => {
  const x = setup(); assert.equal(await x.hooks.chooseFile(x.session), true)
  assert.equal(x.calls.find(c => c[0] === 'pick-file')[1].maxSelectNumber, 1)
  const created = x.calls.find(c => c[0] === 'creator')
  assert.ok(created[2].startsWith('/cache/')); assert.equal(created[3], 'report.pdf')
  assert.equal(x.opened.size, 0)
})

test('saving HTTP attachment uses system creation dialog without broad album permission', async () => {
  const x = setup(); x.deny(); assert.equal(await x.hooks.saveMedia(x.model()), true)
  assert.ok(x.calls.find(c => c[0] === 'download'))
  const dialog = x.calls.find(c => c[0] === 'asset-dialog')
  assert.ok(dialog)
  assert.equal(dialog[1][0], 'file://app/cache/download.mp4')
  assert.equal(dialog[2][0].photoType, 2)
  assert.equal(x.calls.some(c => c[0] === 'permission'), false)
  assert.equal(x.calls.some(c => c[0] === 'asset'), false)
  assert.equal(x.calls.filter(c => c[0] === 'open' && c[1].startsWith('http')).length, 0)
  assert.equal(x.opened.size, 0)
})

test('microphone denial does not create a recorder or a file', async () => {
  const x = setup(); x.deny(); assert.equal(await x.hooks.startRecording(x.session), false)
  assert.equal(x.calls.some(c => c[0] === 'recorder-create'), false)
  assert.equal(x.opened.size, 0)
})

test('recorder prepare failure releases recorder and closes its file descriptor', async () => {
  const x = setup(); x.failRecorder()
  assert.equal(await x.hooks.startRecording(x.session), false)
  assert.equal(x.calls.some(c => c[0] === 'recorder-release'), true)
  assert.equal(x.opened.size, 0)
  assert.equal([...x.data.keys()].some(p => p.includes('voice_')), false)
})

test('cancel during recorder prepare waits for startup and prevents sending', async () => {
  const x = setup(); let resume; x.holdPrepare(new Promise(resolve => { resume = resolve }))
  const start = x.hooks.startRecording(x.session)
  while (!x.calls.some(c => c[0] === 'recorder-create')) await new Promise(resolve => setImmediate(resolve))
  const finish = x.hooks.finishRecording(x.session, true); resume()
  await start; assert.equal(await finish, true)
  assert.equal(x.calls.some(c => c[0] === 'send'), false)
  assert.equal(x.opened.size, 0)
})

test('recorded message has extracted duration in milliseconds', async () => {
  const x = setup(); assert.equal(await x.hooks.startRecording(x.session), true)
  assert.equal(await x.hooks.finishRecording(x.session, false), true)
  const created = x.calls.find(c => c[0] === 'creator' && c[1] === 2)
  assert.equal(created[5], 1450); assert.equal(x.opened.size, 0); assert.equal(x.timers.size, 0)
})

test('recorded reply preserves the original SDK reply and clears only that reply after success', async () => {
  const x = setup(), reply = { message: { messageClientId: 'original' } }, calls = []
  x.session.reply = reply
  x.state.sendPrepared = async (session, message, original) => { calls.push(original); return true }
  assert.equal(await x.hooks.startRecording(x.session), true)
  assert.equal(await x.hooks.finishRecording(x.session, false), true)
  assert.equal(calls[0], reply.message); assert.equal(x.session.reply, undefined)
})
test('failed audio reply keeps its draft reply; a changed reply is never cleared by the old send', async () => {
  for (const success of [false, true]) {
    const x = setup(), reply = { message: { messageClientId: 'original' } }, next = { message: { messageClientId: 'new' } }
    x.session.reply = reply
    x.state.sendPrepared = async () => { if (success) x.session.reply = next; return success }
    assert.equal(await x.hooks.startRecording(x.session), true)
    assert.equal(await x.hooks.finishRecording(x.session, false), success)
    assert.equal(x.session.reply, success ? next : reply)
  }
})

test('audio playback toggles off and cleans model state and file descriptor', async () => {
  const x = setup(); const model = x.model('/cache/audio.m4a'); x.data.set(model.mediaUri, 8)
  await x.hooks.playAudio(model); assert.equal(model.playing, true)
  await x.hooks.playAudio(model); assert.equal(model.playing, false)
  assert.equal(x.opened.size, 0); assert.equal(x.calls.filter(c => c[0] === 'player-release').length, 1)
})

test('external preview receives a local file URI instead of an HTTP URL', async () => {
  const x = setup(); await x.hooks.openFile(x.model())
  assert.ok(x.calls.find(c => c[0] === 'preview')[1].uri.startsWith('file://'))
})

test('ensureLocalMedia deduplicates SDK attachment downloads and updates each model', async () => {
  const x = setup(); let resume; x.holdDownload(new Promise(resolve => { resume = resolve }))
  const first = x.model(), second = x.model()
  const a = x.MessagePlatform.ensureLocalMedia(x.context, first)
  const b = x.MessagePlatform.ensureLocalMedia(x.context, second)
  await new Promise(resolve => setImmediate(resolve)); resume()
  assert.equal(await a, '/cache/download.mp4'); assert.equal(await b, '/cache/download.mp4')
  assert.equal(x.calls.filter(c => c[0] === 'download').length, 1)
  assert.equal(first.localMediaUri, second.localMediaUri)
})

test('photo creator receives decoded image dimensions', async () => {
  const x = setup(); await x.hooks.chooseImage(x.session)
  const created = x.calls.find(c => c[0] === 'creator' && c[1] === 1)
  assert.equal(created[5], 800); assert.equal(created[6], 600)
  assert.equal(x.calls.some(c => c[0] === 'image-release'), true)
})

test('dispose during pending microphone grant does not start recording after page exit', async () => {
  const x = setup(); let resume; x.holdPermission(new Promise(resolve => { resume = resolve }))
  const start = x.hooks.startRecording(x.session)
  const dispose = x.MessagePlatform.dispose(); resume()
  assert.equal(await start, false); await dispose
  assert.equal(x.calls.some(c => c[0] === 'record-start'), false)
  assert.equal(x.opened.size, 0); assert.equal(x.timers.size, 0)
})

test('browser links use openLink without a text/plain MIME constraint', async () => {
  const x = setup(); await x.hooks.openLink('https://example.com/a')
  assert.equal(x.calls.some(c => c[0] === 'link'), true)
  await assert.rejects(x.hooks.openLink('javascript:alert(1)'), /link/i)
})

test('shareFile passes downloaded attachment to the native share panel', async () => {
  const x = setup(); await x.MessagePlatform.shareFile(x.context, x.model())
  assert.equal(x.calls.some(c => c[0] === 'share'), true)
})

test('cancelling the system save dialog does not write an album file or leak descriptors', async () => {
  const x = setup(); x.cancelCreation()
  assert.equal(await x.hooks.saveMedia(x.model()), false)
  assert.equal(x.calls.some(c => c[0] === 'open' && c[1].startsWith('file://media/')), false)
  assert.equal(x.opened.size, 0)
  assert.equal(x.calls.some(c => c[0] === 'photo-release'), true)
})

test('native audio time and duration update the display model without changing the SDK attachment', async () => {
 const x=setup(), model=x.model('/cache/audio.m4a'); x.data.set(model.mediaUri,8)
 const attachment=JSON.stringify(model.message.attachment)
 await x.hooks.playAudio(model)
 const player=x.calls.find(c=>c[0]==='player-create')[1]
 player.emit('durationUpdate',4000);player.emit('timeUpdate',1250)
 assert.equal(model.audioDurationMs,4000);assert.equal(model.audioPositionMs,1250)
 assert.equal(JSON.stringify(model.message.attachment),attachment)
 player.emit('timeUpdate',NaN);assert.equal(model.audioPositionMs,1250)
 player.emit('timeUpdate',9000);assert.equal(model.audioPositionMs,4000)
 await x.hooks.stopAudio();assert.equal(model.audioPositionMs,0);assert.equal(model.audioDurationMs,0)
 player.emit('timeUpdate',2000);assert.equal(model.audioPositionMs,0)
})

test('switching voice rejects late progress from the released native player',async()=>{
 const x=setup(), a=x.model('/cache/a.m4a'), b=x.model('/cache/b.m4a')
 b.message.messageClientId='second';x.data.set(a.mediaUri,8);x.data.set(b.mediaUri,8)
 await x.hooks.playAudio(a);const first=x.calls.find(c=>c[0]==='player-create')[1]
 first.emit('durationUpdate',5000);first.emit('timeUpdate',1000)
 await x.hooks.playAudio(b)
 const second=x.calls.filter(c=>c[0]==='player-create')[1][1]
 second.emit('durationUpdate',8000);second.emit('timeUpdate',2000)
 first.emit('durationUpdate',9000);first.emit('timeUpdate',3000)
 assert.equal(a.audioPositionMs,0);assert.equal(a.audioDurationMs,0)
 assert.equal(b.audioPositionMs,2000);assert.equal(b.audioDurationMs,8000)
 await x.hooks.stopAudio()
})


test('recording meter uses native amplitude and resets on cancellation',async()=>{
 const x=setup();x.setAmplitude(8192)
 assert.equal(await x.hooks.startRecording(x.session),true)
 const tick=[...x.timers.values()][0];tick();await new Promise(resolve=>setImmediate(resolve))
 assert.ok(Math.abs(x.session.recordingLevel-0.5)<0.001)
 assert.ok(Math.abs(x.session.recordingWaveform.at(-1)-8192/32767)<0.00001)
 assert.equal(x.session.recordingWaveform.length,32)
 x.setAmplitude(0);tick();await new Promise(resolve=>setImmediate(resolve))
 assert.equal(x.session.recordingLevel,0)
 for(const [raw,expected] of [[NaN,0],[-5,0],[32767,1],[65535,1]]) {
  x.setAmplitude(raw);tick();await new Promise(resolve=>setImmediate(resolve));assert.equal(x.session.recordingLevel,expected)
 }
 await x.hooks.finishRecording(x.session,true)
 assert.equal(x.session.recordingLevel,0);assert.equal(x.session.recordingWaveform.length,0);assert.equal(x.timers.size,0)
 assert.equal(x.calls.some(c=>c[0]==='send'),false)
})

test('recording meter has one native sample in flight and ignores a result after stop',async()=>{
 const x=setup();let complete;x.holdAmplitude(new Promise(resolve=>{complete=resolve}))
 await x.hooks.startRecording(x.session)
 const tick=[...x.timers.values()][0];tick();tick()
 assert.equal(x.calls.filter(c=>c[0]==='amplitude').length,1)
 await x.hooks.finishRecording(x.session,true)
 complete(32767);await new Promise(resolve=>setImmediate(resolve))
 assert.equal(x.session.recordingLevel,0)
 assert.equal(x.calls.some(c=>c[0]==='send'),false)
})


test('a failed audio preparation releases selection so the first retry can play',async()=>{
 const x=setup(), model=x.model();model.file.size=60
 await assert.rejects(x.hooks.playAudio(model),/invalid/)
 model.file.size=50
 await x.hooks.playAudio(model)
 assert.equal(model.playing,true,'the first retry after the source recovers must start playback')
 assert.equal(x.calls.filter(c=>c[0]==='player-create').length,1)
 await x.hooks.stopAudio()
})

for (const [kind, type] of [['image', 1], ['video', 2]]) {
  test(`combined album dispatches ${kind} by system asset type and releases its temporary query`, async () => {
    const x = setup(); x.selectMedia(type)
    assert.equal(typeof x.hooks.chooseMedia, 'function')
    assert.equal(await x.hooks.chooseMedia(x.session), true)
    const options = x.calls.find(c => c[0] === 'pick-image')[1]
    assert.equal(options.MIMEType, 3); assert.equal(options.maxSelectNumber, 9)
    assert.equal(x.calls.find(c => c[0] === 'asset-query')[1].predicates.value, 'picker://photo')
    assert.equal(x.calls.find(c => c[0] === 'creator')[1], type === 2 ? 3 : 1)
    assert.equal(x.calls.filter(c => c[0] === 'send').length, 1)
    assert.ok(x.calls.some(c => c[0] === 'asset-close'))
    assert.ok(x.calls.some(c => c[0] === 'photo-release'))
    assert.equal(x.calls.some(c => c[0] === 'permission'), false)
    assert.equal(x.opened.size, 0)
  })
  test(`combined capture exposes both modes and sends the returned ${kind} type`, async () => {
    const x = setup(); x.captureMedia(type)
    assert.equal(typeof x.hooks.captureMedia, 'function')
    assert.equal(await x.hooks.captureMedia(x.session), true)
    assert.deepEqual(Array.from(x.calls.find(c => c[0] === 'capture-types')[1]), [1, 2])
    assert.equal(x.calls.find(c => c[0] === 'creator')[1], type === 2 ? 3 : 1)
    assert.equal(x.calls.filter(c => c[0] === 'send').length, 1)
    assert.equal(x.opened.size, 0)
  })
}
test('cancel either combined picker without sending, copying or requesting media permissions', async () => {
  const x = setup(); x.cancelPicker()
  assert.equal(typeof x.hooks.chooseMedia, 'function')
  assert.equal(await x.hooks.chooseMedia(x.session), false)
  assert.equal(await x.hooks.captureMedia(x.session), false)
  assert.equal(x.calls.some(c => ['send', 'creator', 'copy', 'permission', 'asset-query'].includes(c[0])), false)
})
test('failed asset metadata closes the query and cannot silently send a video as an image', async () => {
  const x = setup(); x.failAsset()
  assert.equal(typeof x.hooks.chooseMedia, 'function')
  await assert.rejects(x.hooks.chooseMedia(x.session), /metadata unavailable/)
  assert.ok(x.calls.some(c => c[0] === 'asset-close'))
  assert.ok(x.calls.some(c => c[0] === 'photo-release'))
  assert.equal(x.calls.some(c => ['send', 'creator', 'copy'].includes(c[0])), false)
})
test('sending a recording preserves its native peaks before cleanup and caches them before SDK message creation',async()=>{
 const x=setup();x.setAmplitude(16000);await x.hooks.startRecording(x.session)
 const tick=[...x.timers.values()][0];tick();await new Promise(r=>setImmediate(r));x.setAmplitude(1000);tick();await new Promise(r=>setImmediate(r))
 assert.equal(await x.hooks.finishRecording(x.session,false),true)
 const remembered=x.calls.find(c=>c[0]==='waveform-remember');assert.ok(remembered);assert.equal(remembered[3].length,2);assert.ok(remembered[3][0]>remembered[3][1])
 assert.ok(x.calls.indexOf(remembered)<x.calls.findIndex(c=>c[0]==='creator'&&c[1]===2));assert.equal(x.session.recordingWaveform.length,0)
})

test('system album accepts nine mixed images and videos and sends separate messages in picker order',async()=>{
 const x=setup(),types=[1,2,1,2,1,1,2,1,2],uris=x.selectBatch(types)
 assert.equal(await x.hooks.chooseMedia(x.session),true)
 const options=x.calls.find(c=>c[0]==='pick-image')[1];assert.equal(options.maxSelectNumber,9);assert.equal(options.MIMEType,3)
 assert.deepEqual(x.calls.filter(c=>c[0]==='creator').map(c=>c[1]),types.map(t=>t===2?3:1))
 assert.deepEqual(x.calls.filter(c=>c[0]==='copy').map(c=>c[1]),uris)
 assert.equal(x.calls.filter(c=>c[0]==='send').length,9);assert.equal(x.calls.filter(c=>c[0]==='asset-close').length,9)
 assert.equal(x.calls.some(c=>c[0]==='permission'),false);assert.equal(x.opened.size,0)
})
test('an excessive picker result is capped at nine without opening later items',async()=>{
 const x=setup();x.selectBatch(Array(12).fill(1));await x.hooks.chooseMedia(x.session)
 assert.equal(x.calls.filter(c=>c[0]==='send').length,9);assert.equal(x.calls.filter(c=>c[0]==='asset-query').length,9)
})
test('a failed item does not skip the rest and the batch still reports the failure',async()=>{
 const x=setup();x.selectBatch([1,2,1]);let sends=0
 x.state.sendPrepared=async()=>++sends!==2
 await assert.rejects(x.hooks.chooseMedia(x.session));assert.equal(sends,3);assert.equal(x.opened.size,0)
})
test('bad metadata closes that item and permits the remaining valid selections to send',async()=>{
 const x=setup(),uris=x.selectBatch([1,2,1]);x.failAssetUri(uris[1])
 await assert.rejects(x.hooks.chooseMedia(x.session),/metadata unavailable/)
 assert.equal(x.calls.filter(c=>c[0]==='send').length,2);assert.equal(x.calls.filter(c=>c[0]==='asset-close').length,3);assert.equal(x.opened.size,0)
})
test('late picker completion after logout, disposal or a send prohibition cannot send old selections',async()=>{
 for(const reason of ['account','dispose','gate']){
  const x=setup();x.selectBatch([1,2]);let release
  x.holdPicker(new Promise(r=>{release=r}));const pending=x.hooks.chooseMedia(x.session);await Promise.resolve()
  if(reason==='account')x.setAccount('other')
  if(reason==='dispose')await x.MessagePlatform.dispose()
  if(reason==='gate')x.session.inputAllowed=false
  release();assert.equal(await pending,false);assert.equal(x.calls.some(c=>c[0]==='creator'||c[0]==='send'),false)
 }
})
test('account changes between batch items stop the remaining sends',async()=>{
 const x=setup();x.selectBatch([1,2,1]);let sends=0
 x.state.sendPrepared=async()=>{sends++;x.setAccount('other');return true}
 assert.equal(await x.hooks.chooseMedia(x.session),false);assert.equal(sends,1)
})
test('image, video, file and location sends carry the draft reply and clear only that reply after success',async()=>{
 const calls=[x=>x.hooks.chooseImage(x.session),x=>x.hooks.chooseVideo(x.session),x=>x.hooks.chooseFile(x.session),x=>x.hooks.chooseLocation(x.session)]
 for(const call of calls){
  const x=setup(),reply={message:{messageClientId:'original'}},sent=[]
  x.session.reply=reply
  x.state.sendPrepared=async(_session,message,original)=>{sent.push(original);return true}
  assert.equal(await call(x),true)
  assert.equal(sent[0],reply.message);assert.equal(x.session.reply,undefined)
 }
})
test('failed or superseded media reply keeps the current draft reply',async()=>{
 for(const success of [false,true]){
  const x=setup(),reply={message:{messageClientId:'original'}},next={message:{messageClientId:'new'}}
  x.session.reply=reply
  x.state.sendPrepared=async()=>{if(success)x.session.reply=next;return success}
  assert.equal(await x.hooks.chooseFile(x.session),success)
  assert.equal(x.session.reply,success?next:reply)
 }
})
test('a later media reply switches the sent reference, and multi-select attaches only to the first message',async()=>{
 const x=setup(),first={message:{messageClientId:'first'}},second={message:{messageClientId:'second'}},sent=[]
 x.session.reply=first
 x.state.sendPrepared=async(_session,message,original)=>{sent.push(original);return true}
 assert.equal(await x.hooks.chooseImage(x.session),true)
 assert.equal(sent[0],first.message)
 x.session.reply=second
 assert.equal(await x.hooks.chooseImage(x.session),true)
 assert.equal(sent[1],second.message)
 const y=setup(),reply={message:{messageClientId:'original'}},replies=[]
 y.session.reply=reply;y.selectBatch([1,2]);y.state.sendPrepared=async(_session,_message,original)=>{replies.push(original);return true}
 assert.equal(await y.hooks.chooseMedia(y.session),true)
 assert.deepEqual(replies,[reply.message,undefined])
})
