const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { deferred, settle } = require('./state-harness.cjs')
function harness() {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamAvatarPanel.ets'), 'utf8')
  const methods = source.slice(source.indexOf('  private current('), source.indexOf('  @Builder', source.indexOf('  private current(')))
  let account = 'self'; const calls = []; const selection = deferred(); const save = deferred()
  const pixels = { release: async () => calls.push('pixels-release') }
  const imageSource = { createPixelMap: async () => pixels, release: async () => calls.push('source-release') }
  const context = { exports: {}, ChatCore: { sdk: { loginService: { getLoginUser: () => account } } },
    photoAccessHelper: { PhotoSelectOptions: class {}, PhotoViewMIMETypes: { IMAGE_TYPE: 'image' }, PhotoViewPicker: class { select() { return selection.promise } } },
    image: { createImageSource: () => imageSource }, fileIo: { OpenMode: { READ_ONLY: 0 }, open: async () => ({ fd: 1 }), close: async () => calls.push('file-close') },
    pickTeamAvatarPhoto: async () => (await selection.promise).photoUris[0] ?? '',
    uploadTeamAvatarUri: async () => { calls.push('upload'); return 'https://avatar' },
    promptAction: { showToast: () => calls.push('toast') }, $r: value => value }
  const cls = `export class Panel {
    active = true; currentAccount = 'self'; busy = false; editable = true; changed = true;
    sessionValid = () => true; editing = true; avatar = 'https://old'; selectedAvatar = 'https://preset';
    getUIContext = () => ({ getHostContext: () => ({ cacheDir: '/cache' }), getComponentSnapshot: () => ({ get: async () => pixels }) });
    onPreview = uri => calls.push('preview:' + uri);
    onSave = async url => { calls.push('save'); return save.promise }; onClose = () => calls.push('close'); onPickerChange = value => calls.push(value ? 'picker-open' : 'picker-close');
    ${methods}
  }`
  vm.runInNewContext(ts.transpileModule(cls, { compilerOptions: { module: 1, target: 9 } }).outputText, { ...context, calls, save, pixels })
  return { panel: new context.exports.Panel(), calls, selection, save, setAccount: value => account = value }
}
test('album decodes the selected URI and updates only through the panel upload/save contract', async () => {
  const h = harness(); const pending = h.panel.album()
  h.selection.resolve({ photoUris: ['photo://one'] }); await settle()
  assert.equal(h.calls[0], 'picker-open')
  assert.equal(h.calls.includes('upload'), true)
  assert.equal(h.calls.includes('save'), true)
  h.save.resolve(true); await pending
  assert.equal(h.calls.includes('close'), true)
  assert.equal(h.calls.at(-1), 'picker-close')
})
test('an album picker returned to a hidden panel cannot upload or update a group', async () => {
  const h = harness(); const pending = h.panel.album(); h.panel.active = false
  h.selection.resolve({ photoUris: ['photo://one'] }); await pending
  assert.equal(h.calls.includes('upload'), false)
  assert.equal(h.calls.includes('save'), false)
})
test('a previous panel save completion cannot close a newer avatar panel', async () => {
  const h = harness(); const pending = h.panel.album()
  h.selection.resolve({ photoUris: ['photo://one'] }); await settle()
  h.panel.active = false; h.save.resolve(true); await pending
  assert.equal(h.calls.includes('close'), false)
})
test('preset save uses its cross-platform URL directly without an upload', async () => {
  const h = harness(); const pending = h.panel.save(); await settle()
  assert.equal(h.calls.includes('upload'), false)
  assert.equal(h.calls.includes('save'), true)
  h.save.resolve(true); await pending
  assert.equal(h.calls.includes('close'), true)
})
test('a preset completion cannot close a hidden or newer panel', async () => {
  const h = harness(); const pending = h.panel.save(); await settle()
  h.panel.active = false; h.save.resolve(true); await pending
  assert.equal(h.calls.includes('close'), false)
})
test('cancel restores the persisted avatar and discards the preset draft', () => {
  const h = harness(); h.panel.selectedAvatar = 'https://changed'; h.panel.resetDraft()
  assert.equal(h.panel.selectedAvatar, 'https://old')
})
test('a selected photo is shown locally while its remote save is still pending',async()=>{const h=harness();const pending=h.panel.album();h.selection.resolve({photoUris:['photo://one']});await settle();assert.equal(h.panel.selectedAvatar,'photo://one');h.save.resolve(true);await pending})

test('local preview reaches the group profile only after the SDK save succeeds',async()=>{const h=harness(),job=h.panel.album();h.selection.resolve({photoUris:['photo://one']});await settle();assert.ok(h.calls.includes('preview:photo://one'));h.save.resolve(true);await job;assert.ok(h.calls.includes('preview:photo://one'))})
test('a rejected SDK avatar update restores the previous editor choice and never publishes its preview',async()=>{const h=harness(),job=h.panel.album();h.selection.resolve({photoUris:['photo://one']});await settle();h.save.resolve(false);await job;assert.equal(h.panel.selectedAvatar,'https://preset');assert.ok(h.calls.includes('preview:photo://one'));assert.ok(h.calls.includes('preview:https://preset'))})
