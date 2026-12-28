const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const test = require('node:test'), assert = require('node:assert/strict')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file = path.join(__dirname, '../src/main/ets/view/ComposerDocument.ts')
let logic = {}
if (fs.existsSync(file)) {
  const context = { exports: {} }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  logic = context.exports
}
const tokens = ['[大笑]', '[开心]', '[OK]', '💯', '❤️']
function parse(text) {
  assert.equal(typeof logic.ComposerDocument, 'function')
  return logic.ComposerDocument.parse(text, tokens)
}

test('token images occupy one editor offset while UTF16 text and protocol tokens remain unchanged', () => {
  const document = parse('a[大笑]😀[开心]\nع')
  assert.equal(document.text, 'a[大笑]😀[开心]\nع')
  assert.equal(document.richLength, 7)
  assert.deepEqual(Array.from(document.parts, part => [part.text, part.image]), [
    ['a', false], ['[大笑]', true], ['😀', false], ['[开心]', true], ['\nع', false]
  ])
  assert.equal(document.toLogical(2), 5)
  assert.equal(document.toLogical(4), 7)
  assert.equal(document.toRich(5), 2)
  assert.equal(document.toRich(7), 4)
})

test('every rich boundary round trips and logical offsets inside tokens snap without splitting images', () => {
  const document = parse('[OK]甲[大笑][开心]z')
  for (let rich = 0; rich <= document.richLength; rich++) {
    assert.equal(document.toRich(document.toLogical(rich)), rich)
  }
  assert.equal(document.toRich(2), 0)
  assert.equal(document.toRich(2, true), 1)
  assert.equal(document.toLogical(-3), 0)
  assert.equal(document.toLogical(999), document.text.length)
})

test('selection replacement and one-position backspace remove whole tokens and preserve following @ text', () => {
  const document = parse('a[大笑]@Amy z')
  const deleted = document.replace(1, 2, '')
  assert.equal(deleted.text, 'a@Amy z')
  assert.equal(deleted.cursor, 1)
  const replacement = document.replace(1, 7, '[开心]')
  assert.equal(replacement.text, 'a[开心]z')
  assert.equal(replacement.cursor, 5)
})

test('new unified emoji tokens occupy one editor offset beside legacy tokens', () => {
  const document = parse('a[大笑]💯❤️[OK]')
  assert.deepEqual(Array.from(document.parts, part => [part.text, part.image]), [
    ['a', false], ['[大笑]', true], ['💯', true], ['❤️', true], ['[OK]', true]
  ])
  assert.equal(document.richLength, 5)
  assert.equal(document.toLogical(2), 5)
  assert.equal(document.toLogical(4), 9)
})

test('unknown, incomplete and escaped-looking tokens stay literal; plain pasted tokens become images', () => {
  const value = '[不存在][大笑 incomplete [OK]'
  const document = parse(value)
  assert.equal(document.text, value)
  assert.equal(document.parts.filter(part => part.image).length, 1)
  const pasted = parse(parse('first').replace(0, 5, '[开心]\n@B ').text)
  assert.equal(pasted.richLength, 5)
  assert.equal(pasted.toLogical(1), 4)
})

test('a native snapshot can contain literal token text until IME composition commits', () => {
  parse('')
  const native = new logic.ComposerDocument([
    new logic.ComposerPart('[大笑]', true), new logic.ComposerPart('x[开心]', false)
  ])
  assert.equal(native.richLength, 6)
  assert.equal(native.toLogical(2), 5)
  assert.equal(native.toLogical(6), 9)
  assert.equal(parse(native.text).richLength, 3)
})

test('real ChatSession @ ranges stay logical across insertion, deletion and mention selection after images', () => {
  const { harness } = require('./state-harness.cjs')
  const session = harness().state.session('group:team')
  session.inputAllowed = true
  session.updateDraft('[大笑]@Am')
  session.cursorPosition = session.draft.length
  session.insertMention('amy', 'Amy')
  assert.equal(session.mentions[0].start, 4)
  assert.equal(session.mentions[0].end, 9)
  assert.equal(parse(session.draft).toRich(session.cursorPosition), 6)
  let edit = parse(session.draft).replace(0, 0, '[开心]')
  session.updateDraft(edit.text); session.cursorPosition = edit.cursor
  assert.equal(session.mentions[0].start, 8)
  edit = parse(session.draft).replace(0, 1, '')
  session.updateDraft(edit.text)
  assert.equal(session.mentions[0].start, 4)
  assert.equal(session.mentions[0].accountId, 'amy')
  edit = parse(session.draft).replace(2, 3, 'x')
  session.updateDraft(edit.text)
  assert.equal(session.mentions.length, 0, 'editing inside a mention invalidates its existing protocol metadata')
})

test('emoji grid gives the complete cell a button hit area and routes insertion through the editor selection', () => {
  const panel = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ComposerPanels.ets'), 'utf8')
  const composer = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ChatComposer.ets'), 'utf8')
  assert.match(panel, /Button\(\{ type: ButtonType.Normal \}\)[\s\S]*?\.width\('100%'\)\.height\(44\)/)
  assert.doesNotMatch(panel, /this\.session\.draft \+ emoji\.token/)
  assert.match(composer, /RichEditor\(\{ controller: this\.controller\.native \}\)/)
  assert.match(composer, /onEmoji:.*this\.insertEmoji/)
  assert.match(composer, /\.enterKeyType\(EnterKeyType\.NEW_LINE\)/)
  assert.doesNotMatch(composer, /keepEditableState\(\)/)
  assert.match(panel, /Math\.floor\(width \/ 44\)/, 'narrow viewports reduce columns to retain 44vp hit areas')
})

test('emoji panel keeps group switching and backspace in a fixed-height bottom row', () => {
  const panel = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ComposerPanels.ets'), 'utf8')
  const composer = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ChatComposer.ets'), 'utf8')
  assert.match(panel, /@Event onBackspace/)
  assert.match(panel, /private emojiBottomBar\(\)/)
  assert.match(panel, /this\.emojiGroupButton\(group\)/)
  assert.match(panel, /this\.emojiBackspace\(\)/)
  assert.match(panel, /Image\(\$r\('app\.media\.os_emoji_group'\)\)/)
  assert.match(panel, /Image\(\$r\('app\.media\.os_emoji_backspace'\)\)/)
  assert.match(panel, /\.height\(COMPOSER_PANEL_HEIGHT\)/, 'emoji panel height stays unchanged')
  assert.match(panel, /\.layoutWeight\(1\)/, 'scroll area yields space to the bottom row instead of being covered')
  assert.match(composer, /onBackspace: \(\) => this\.deleteEmoji\(\)/)
  assert.match(composer, /controller\.backspace\(\)/)
  assert.ok(fs.existsSync(path.join(__dirname, '../../chat_core_os/src/main/resources/base/media/os_emoji_group.png')))
  assert.ok(fs.existsSync(path.join(__dirname, '../../chat_core_os/src/main/resources/base/media/os_emoji_backspace.png')))
})

test('meeting attachment panel exposes only album and file; calls live in the single-chat header', () => {
  const panel = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ComposerPanels.ets'), 'utf8')
  assert.match(panel, /chooseMedia\(session\)/)
  assert.match(panel, /chooseFile\(session\)/)
  assert.equal((panel.match(/this\.attachment\(/g) ?? []).length, 2)
  assert.doesNotMatch(panel, /onCall|sendGuess|chooseLocation|captureMedia/)
})

test('API17 placeholder shares the 24vp input line box without intercepting rich editor touches', () => {
  const composer = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ChatComposer.ets'), 'utf8')
  assert.match(composer, /\.placeholder\(this\.session\.groupMuted \? \$r\('app\.string\.os_member_muted'\) : \$r\('app\.string\.os_msg_placeholder'\),\s*\{ font: \{ size: 14 \}, fontColor: Color\.Transparent \}\)/)
  const placeholder = composer.match(/if \(this\.placeholderVisible\) \{([\s\S]*?)\n      \}/)?.[1] ?? ''
  assert.match(placeholder, /\.fontSize\(14\)\.lineHeight\(24\)/)
  assert.match(placeholder, /\.height\(40\)/)
  assert.match(placeholder, /top: 8, bottom: 8/)
  assert.match(placeholder, /hitTestBehavior\(HitTestMode\.None\)/)
  assert.match(composer, /private refreshPlaceholder\(\): void[\s\S]*?native\.getSpans\(\)/)
})
