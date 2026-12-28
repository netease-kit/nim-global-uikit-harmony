const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const test = require('node:test'), assert = require('node:assert/strict')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function setup() {
  class NativeEditor {
    parts = []; caret = 0; selection = [0, 0]; preview = ''; renders = 0; editing = true; styles = []; typingStyle = {}
    getCaretOffset() { return this.caret }
    setCaretOffset(offset) { this.caret = offset; this.selection = [offset, offset]; return true }
    getSelection() { return { selection: this.selection } }
    setSelection(start, end) { this.selection = [start, end]; this.caret = end }
    stopEditing() { this.editing = false; this.selection = [0, 0] }
    getPreviewText() { return { value: this.preview } }
    setTypingStyle(style) { this.typingStyle = style }
    updateSpanStyle(style) { this.styles.push(style) }
    updateParagraphStyle() {}
    deleteSpans() { this.parts = []; this.renders++ }
    addTextSpan(value) { this.parts.push({ value }); this.onMutation?.() }
    addImageSpan(valueResourceStr) { this.parts.push({ valueResourceStr }); this.onMutation?.() }
    getSpans() {
      let offset = 0
      return this.parts.map(part => {
        const length = part.value === undefined ? 1 : part.value.length
        const result = { ...part, spanPosition: { spanRange: [offset, offset + length] }, offsetInSpan: [0, length] }
        offset += length
        return result
      })
    }
  }
  function load(name, dependencies = {}) {
    const file = path.join(__dirname, `../src/main/ets/view/${name}`)
    assert.ok(fs.existsSync(file), `${name} must exist`)
    const context = { exports: {}, RichEditorController: NativeEditor, TextAlign: { Start: 0 }, Color: { Black: '#000' },
      ImageSpanAlignment: { CENTER: 0 }, MenuPolicy: { HIDE: 1 }, require: id => dependencies[id] }
    vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, context)
    return context.exports
  }
  const icons = [{ token: '[大笑]', icon: { id: 10, type: 20000, params: ['app.media.one'] } },
    { token: '[开心]', icon: { id: 11, type: 20000, params: ['app.media.two'] } }]
  const catalog = { input: () => icons, tokens: () => icons.map(item => item.token), compat: () => icons,
    fromToken: token => icons.find(item => item.token === token) }
  const logic = load('ComposerDocument.ts')
  const { ComposerEditorController } = load('ComposerEditorController.ets', {
    './ComposerDocument': logic, '@nimkit-overseas/chat_core_os': { OsEmojiCatalog: catalog }
  })
  return { editor: new ComposerEditorController(), icons }
}

test('rich controller restores real tokens as images and maps external logical caret to native offset', () => {
  const { editor } = setup()
  editor.attach('x[大笑]@Amy ', 10, '#111')
  assert.equal(editor.native.getSpans()[1].valueResourceStr.id, 10)
  assert.equal(editor.native.caret, 7)
  editor.caretPosition(5)
  assert.equal(editor.native.caret, 2)
  assert.equal(editor.cursorPosition, 5)
})

test('blur preserves a selected range so a panel emoji replaces that range instead of appending', () => {
  const { editor } = setup()
  editor.attach('ab[大笑]cd', 8, '#111')
  editor.selectionChanged(1, 4)
  editor.native.selection = [1, 4]
  editor.stopEditing()
  editor.selectionChanged(0, 0)
  const edit = editor.insert('[开心]')
  assert.equal(edit.text, 'a[开心]d')
  assert.equal(edit.cursor, 5)
})

test('ordinary typing before an image updates the projection without rebuilding or corrupting token identity', () => {
  const { editor, icons } = setup()
  editor.attach('[大笑]@A', 6, '#111')
  const renders = editor.native.renders
  editor.native.parts = [{ value: 'new' }, { valueResourceStr: { ...icons[0].icon } }, { value: '@A' }]
  assert.equal(editor.nativeChanged(6), 'new[大笑]@A')
  assert.equal(editor.cursorPosition, 9)
  assert.equal(editor.native.renders, renders)
})

test('pasted token text normalizes into images and preserves the post-paste logical caret', () => {
  const { editor } = setup()
  editor.attach('', 0, '#111')
  editor.native.parts = [{ value: '[开心]\n@' }]
  assert.equal(editor.nativeChanged(6), '[开心]\n@')
  assert.equal(editor.native.caret, 3)
  assert.equal(editor.cursorPosition, 6)
  assert.equal(editor.native.getSpans().length, 2)
})

test('IME preview is never rebuilt, then committed tokens normalize when composition ends', () => {
  const { editor } = setup()
  editor.attach('', 0, '#111')
  const renders = editor.native.renders
  editor.native.parts = [{ value: '[大笑]' }]; editor.native.preview = '[大笑]'
  editor.nativeChanged(4)
  assert.equal(editor.native.renders, renders)
  editor.native.preview = ''
  editor.nativeChanged(4)
  assert.equal(editor.native.getSpans()[0].valueResourceStr.id, 10)
})

test('copy and cut expose logical tokens while programmatic reconstruction cannot produce recursive draft events', () => {
  const { editor } = setup()
  let recursive = 0
  editor.native.onMutation = () => { if (editor.nativeChanged() !== undefined) recursive++ }
  editor.attach('x[开心]y', 6, '#111')
  editor.selectionChanged(1, 2)
  assert.equal(editor.selectedText(), '[开心]')
  assert.equal(editor.insert('').text, 'xy')
  assert.equal(recursive, 0)
})

test('sending-clear and remount reconstruct only current draft and unsupported pasted images are rejected', () => {
  const { editor } = setup()
  editor.attach('[大笑]', 4, '#111')
  editor.synchronize('', 0)
  assert.equal(editor.native.getSpans().length, 0)
  assert.equal(editor.acceptChange({ replacedImageSpans: [{ valueResourceStr: 'file://photo' }], replacedSymbolSpans: [] }), false)
  editor.detach()
  editor.synchronize('new[开心]', 7)
  editor.attach('new[开心]', 7, '#111')
  assert.equal(editor.native.getSpans()[1].valueResourceStr.id, 11)
})

test('late programmatic change callbacks cannot move the caret or rewrite the draft after restore', () => {
  const { editor } = setup()
  editor.attach('abc[开心]z', 7, '#111')
  const caret = editor.cursorPosition
  assert.equal(editor.nativeChanged(0), undefined)
  assert.equal(editor.cursorPosition, caret)
})

test('native resource IDs remain sufficient when the platform omits the original resource parameters', () => {
  const { editor } = setup()
  editor.attach('[大笑]', 4, '#111')
  editor.native.parts = [{ value: 'x' }, { valueResourceStr: { id: 10, type: 20000 } }]
  assert.equal(editor.nativeChanged(2), 'x[大笑]')
})

test('mention highlights project logical ranges through emoji images without changing content or the current selection', () => {
  const { editor } = setup()
  const mentions = [{ start: 4, end: 9, text: '@Amy ', accountId: 'amy', all: false }]
  editor.setMentions(mentions, '#1861DF')
  editor.attach('[大笑]@Amy z', 10, '#111')
  const highlight = editor.native.styles.find(style => style.textStyle.fontColor === '#1861DF')
  assert.equal(highlight.start, 1); assert.equal(highlight.end, 6)
  assert.equal(editor.native.typingStyle.fontColor, '#111', 'ordinary typing never inherits the trailing mention color')
  editor.native.setSelection(2, 5); editor.selectionChanged(2, 5)
  const renders = editor.native.renders
  editor.native.styles = []
  editor.setMentions([], '#1861DF')
  assert.equal(editor.native.renders, renders)
  assert.deepEqual(editor.native.selection, [2, 5])
  assert.ok(editor.native.styles.every(style => style.textStyle.fontColor === '#111'))
})

test('mention styling retains the original ranges reference and restores ordinary and mention colors after a theme update', () => {
  const { editor } = setup()
  const mentions = []
  editor.setMentions(mentions, '#1861DF')
  editor.attach('@Amy z', 6, '#111')
  mentions.push({ start: 0, end: 5, text: '@Amy ', accountId: 'amy', all: false })
  editor.native.styles = []
  editor.setColor('#DDD')
  assert.equal(editor.native.styles[0].textStyle.fontColor, '#DDD')
  assert.equal(editor.native.styles.at(-1).textStyle.fontColor, '#1861DF')
  assert.equal(editor.native.typingStyle.fontColor, '#DDD')
  assert.equal(mentions[0].start, 0)
})

test('IME preview defers span restyling until commit and stale ranges never color unrelated text', () => {
  const { editor } = setup()
  editor.attach('@Amy x', 6, '#111')
  editor.native.preview = 'x'; editor.native.styles = []
  editor.setMentions([{ start: 0, end: 5, text: '@Amy ', accountId: 'amy', all: false }], '#1861DF')
  assert.equal(editor.native.styles.length, 0)
  editor.native.preview = ''
  editor.nativeChanged(6)
  assert.equal(editor.native.styles.at(-1).textStyle.fontColor, '#1861DF')
  editor.native.styles = []
  editor.synchronize('plain text', 10)
  assert.ok(editor.native.styles.every(style => style.textStyle.fontColor === '#111'))
})

test('native media resource URI after an image preserves following @ and its logical mention offset', () => {
  const { editor } = setup()
  editor.attach('[大笑]', 4, '#111')
  const renders = editor.native.renders
  // Device getSpans returns resource:///335544570.png, not the Resource passed to addImageSpan.
  editor.native.parts = [{ valueResourceStr: 'resource:///10.png' }, { value: '@' }]
  assert.equal(editor.nativeChanged(2), '[大笑]@')
  assert.equal(editor.cursorPosition, 5)
  assert.equal(editor.native.renders, renders, 'native typing must not rebuild the document')
  assert.equal(editor.nativeChanged(2), undefined, 'the later input callback is idempotent')
  editor.synchronize('[大笑]@Amy ', 9)
  editor.caretPosition(9)
  assert.equal(editor.native.caret, 6)
})

test('multiple resolved emoji resources preserve text edits and logical mention offsets between images', () => {
  const { editor } = setup()
  editor.attach('[大笑][开心]', 8, '#111')
  editor.native.parts = [{ valueResourceStr: 'resource:///10.png' }, { value: 'أ@' }, { valueResourceStr: 'resource:///11.png' }]
  assert.equal(editor.nativeChanged(3), '[大笑]أ@[开心]')
  assert.equal(editor.cursorPosition, 6)
  editor.selectionChanged(1, 2)
  assert.equal(editor.selectedText(), 'أ')
  assert.equal(editor.insert('').text, '[大笑]@[开心]')
})

test('emoji panel backspace removes the token before the caret and selected range', () => {
  const { editor } = setup()
  editor.attach('a[大笑]', 5, '#111')
  editor.caretPosition(5)
  const edit = editor.backspace()
  assert.equal(edit.text, 'a')
  assert.equal(edit.cursor, 1)
  editor.attach('x[大笑]y', 6, '#111')
  editor.selectionChanged(1, 2)
  const selected = editor.backspace()
  assert.equal(selected.text, 'xy')
  assert.equal(selected.cursor, 1)
})

test('only catalog media resource URIs are accepted as pasted emoji images', () => {
  const { editor } = setup()
  for (const source of ['resource:///10.png', 'resource:///11.png']) {
    assert.equal(editor.acceptChange({ replacedImageSpans: [{ valueResourceStr: source }], replacedSymbolSpans: [] }), true)
  }
  for (const source of ['resource:///999.png', 'file:///10.png', 'https://example.com/10.png', 'resource:///10.png/other']) {
    assert.equal(editor.acceptChange({ replacedImageSpans: [{ valueResourceStr: source }], replacedSymbolSpans: [] }), false)
  }
})

test('recording teardown tolerates a native selection disappearing and detaches before later editor callbacks', () => {
  const { editor } = setup()
  editor.attach('@Amy ', 5, '#111')
  editor.native.getSelection = () => undefined
  assert.doesNotThrow(() => editor.stopEditing())
  editor.detach()
  assert.equal(editor.isReady, false)
  editor.native.getSelection = () => { throw Error('editor already removed') }
  assert.doesNotThrow(() => editor.stopEditing())
  const composer = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ChatComposer.ets'), 'utf8')
  assert.match(composer, /onDisAppear\(\(\) => this.controller.detach\(\)\)/)
  const record = composer.slice(composer.indexOf('  private record()'),composer.indexOf('  private finishRecord('))
  assert.doesNotMatch(record, /controller.detach/)
})
