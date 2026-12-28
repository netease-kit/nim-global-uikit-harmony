const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.join(__dirname, '../src/main/ets')
function fixture(file, methods, extras = {}) {
  const source = fs.readFileSync(path.join(root, file), 'utf8')
  let bodies = methods.map(name => {
    const regular = source.indexOf(`  private ${name}(`)
    const start = regular >= 0 ? regular : source.indexOf(`  private async ${name}(`)
    assert.ok(start >= 0, `missing behavior ${name}`)
    return source.slice(start, source.indexOf('\n  }', start) + 4).replace('private ', '')
      .replace(/\b(Text|Column|Row)\(([^)]*)\)\s*\{/g, '$1($2); {').replace(/\}\s*\./g, '}; Style.')
  }).join('\n')
  if (source.includes('  private outgoing(): boolean {') && !methods.includes('outgoing')) {
    bodies += '\noutgoing() { return this.model.message.isSelf && !this.forceIncoming }'
  }
  const calls = []
  const style = new Proxy({}, { get: (_, name) => (...args) => { calls.push([name, ...args]); return style } })
  const context = { exports: {}, $r: key => key, Text: (...args) => { calls.push(['text', ...args]); return style }, Span: text => { calls.push(['span', text]); return style },
    ImageSpan: () => style, ForEach: (items, callback) => items.forEach(callback), Style: style,
    CopyOptions: { None: 0, InApp: 1 }, WordBreak: { BREAK_WORD: 0 }, TextAlign: { Start: 0, End: 1 },
    FontWeight: { Medium: 1 }, MESSAGE_TITLE_MAX_LINES: 2,
    TextOverflow: { Ellipsis: 0 }, ImageSpanAlignment: { CENTER: 0 }, MESSAGE_TEXT_MAX_LINES: 10,
    ...extras }
  vm.runInNewContext(ts.transpileModule(`class Page {${bodies}}; exports.Page = Page`,
    { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  return { page: new context.exports.Page(), calls }
}
test('text and multi-line taps open the original message route; selection and recalled text do not navigate', () => {
  const { page } = fixture('pages/ChatPage.ets', ['openMessage'], { RouteNames: { MESSAGE_TEXT: 'text', MEDIA_PREVIEW: 'media' } })
  const routes = [], selected = []
  page.session = { selecting: false, toggleSelected: model => selected.push(model) }
  page.navigate = (...args) => routes.push(args)
  for (const model of [{ message: { messageType: 0, messageClientId: 'plain' } },
    { message: { messageType: 100, messageClientId: 'multi' }, multiLine: { title: 'title', body: 'body' } }]) page.openMessage(model)
  assert.deepEqual(routes, [['text', 'plain'], ['text', 'multi']])
  page.openMessage({ recalled: true, message: { messageType: 0, messageClientId: 'recalled' } })
  page.session.selecting = true
  const model = { message: { messageType: 0, messageClientId: 'selected' } }
  page.openMessage(model)
  assert.equal(routes.length, 2)
  assert.equal(selected[0], model)
})
test('quote summaries distinguish call, merge and built-in/custom messages, and locate recalled placeholders only when a model exists', () => {
  const { page } = fixture('view/MessageQuote.ets', ['summary', 'locate'], {
    parseGuess: raw => raw === 'guess' ? 2 : undefined, guessLabel: value => `guess:${value}`
  })
  const cases = [
    [{ message: { messageType: 12 }, call: { type: 1 } }, 'app.string.os_msg_voice_call'],
    [{ message: { messageType: 12 }, call: { type: 2 } }, 'app.string.os_msg_video_call'],
    [{ message: { messageType: 100 }, merge: { sessionName: 'Group' } }, 'app.string.os_msg_chat_history'],
    [{ message: { messageType: 100, attachment: { raw: 'guess' } } }, 'guess:2'],
    [{ message: { messageType: 100 }, customSummary: 'Poll: Friday' }, 'Poll: Friday'],
    [{ message: { messageType: 100 }, multiLine: {}, copyText: 'Title\nBody' }, 'Title\nBody'],
    [{ message: { messageType: 6 }, file: { name: 'report.pdf' } }, 'report.pdf']
  ]
  for (const [model, expected] of cases) { page.model = model; assert.equal(page.summary(), expected) }
  const located = []; page.onLocate = model => located.push(model)
  const recalled = { recalled: true, message: { messageClientId: 'original' } }
  page.model = recalled
  assert.equal(page.summary(), 'app.string.os_msg_reply_unavailable')
  page.locate(); assert.equal(located[0], recalled)
  page.model = undefined; page.locate(); assert.equal(located.length, 1)
})
test('rich text caps list lines and opens detail, while history/detail remain complete and selectable without navigation', () => {
  const parts = [{ text: '@Amy ', mention: true }, { text: '[笑]', emoji: { icon: 'emoji' } }, { text: 'https://example.com', link: true }]
  const { page, calls } = fixture('view/MessageBody.ets', ['richText', 'textLineLimit', 'openText'], { messageTextParts: () => parts, Color: { Transparent: 'transparent' } })
  page.model = { message: { messageType: 0, text: '@Amy [笑]https://example.com', isSelf: true } }
  page.bubbleStyle = true; page.historyContent = false; page.textSelectable = false; page.overflowing = true
  page.bodyTextController = {}
  page.measureOverflow = () => {}
  const opened = [], links = []
  page.onOpen = model => opened.push(model); page.onLink = link => links.push(link)
  page.richText(page.model.message.text)
  assert.equal(calls.find(([name]) => name === 'text')[2].controller, page.bodyTextController)
  assert.equal(calls.find(([name]) => name === 'maxLines')[1], 10)
  assert.equal(calls.find(([name]) => name === 'copyOption')[1], 0)
  assert.equal(calls.find(([name]) => name === 'textAlign')[1], 0)
  const callbacks = calls.filter(([name]) => name === 'onClick').map(([, callback]) => callback)
  callbacks[1](); assert.deepEqual(links, ['https://example.com'])
  callbacks.at(-1)(); assert.equal(opened[0], page.model)
  calls.length = 0; page.historyContent = true; page.textSelectable = true
  page.richText(page.model.message.text)
  assert.equal(calls.find(([name]) => name === 'maxLines')[1], 2147483647)
  assert.equal(calls.find(([name]) => name === 'copyOption')[1], 1)
  calls.filter(([name]) => name === 'onClick').at(-1)[1](); assert.equal(opened.length, 1)
})
test('text detail resolves the existing session model by reference and copies original protocol text without editing', async () => {
  let copied
  const { page } = fixture('pages/MessageTextPage.ets', ['load', 'copy'], {
    pasteboard: { MIMETYPE_TEXT_PLAIN: 'text/plain', createData: (_, value) => value,
      getSystemPasteboard: () => ({ setData: async value => { copied = value } }) }
  })
  const original = { message: { messageClientId: 'id', messageType: 0, text: '@Amy [笑] https://example.com' }, copyText: '@Amy [笑] https://example.com' }
  const session = { messages: [original] }
  page.state = { session: id => { assert.equal(id, 'conversation'); return session } }
  page.load({ conversationId: 'conversation', messageClientId: 'id' })
  assert.equal(page.model, original)
  await page.copy(); assert.equal(copied, original.copyText)
  original.recalled = true; copied = undefined
  await page.copy(); assert.equal(copied, undefined)
  page.load({ conversationId: 'conversation', messageClientId: 'missing' })
  assert.equal(page.model, undefined)
})
function realTextParts() {
  const catalog = { exports: {}, $r: key => key }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(root, '../../../../chat_core_os/src/main/ets/config/OsEmoji.ets'), 'utf8'),
    { compilerOptions: { target: 9, module: 1 } }).outputText, catalog)
  const context = { exports: {}, require: () => catalog.exports }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(root, 'logic/MessageText.ets'), 'utf8'),
    { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  return context.exports.messageTextParts
}
test('real emoji token projection and native Text line ranges gate detail at the ten-line boundary', () => {
  const messageTextParts = realTextParts()
  const { page } = fixture('view/MessageBody.ets', ['measureOverflow', 'openText', 'textLineLimit'], { messageTextParts })
  let lines = 10, end = 100
  const indices = [], opened = []
  page.bodyTextController = { getLayoutManager: () => ({ getLineCount: () => lines,
    getLineMetrics: index => { indices.push(index); return { endIndex: end } } }) }
  page.getUIContext = () => { throw Error('plain-text measurement cannot represent ImageSpan') }
  page.onOpen = model => opened.push(model); page.historyContent = false
  // These 600 protocol characters are exactly 100 native ImageSpan positions, not 600 text glyphs.
  page.model = { message: { messageType: 0, text: '[阿弥陀佛]'.repeat(100) } }
  assert.equal(messageTextParts(page.model.message.text).filter(part => part.emoji).length, 100)
  page.openText(); assert.equal(opened.length, 0, 'exactly ten lines with all 100 images visible must not open detail')
  end = 99; page.openText(); assert.equal(opened.length, 1, 'one clipped native image position opens detail')
  lines = 9; end = 100; page.openText(); assert.equal(opened.length, 1)
  lines = 10; end = 100; page.openText(); assert.equal(opened.length, 1, 'latest layout replaces retained overflow state')
  assert.ok(indices.every(index => index === 9))
  page.model.message.text = '😀' + '[阿弥陀佛]'.repeat(98)
  end = 100; page.openText(); assert.equal(opened.length, 1, 'surrogate pairs retain their two native UTF16 positions')
  page.historyContent = true; end = 1; page.openText(); assert.equal(opened.length, 1)
})
test('multi-line titles use their own native layout and remain capped and openable when the body is short', () => {
  const { page, calls } = fixture('view/MessageBody.ets', ['titleText', 'measureOverflow', 'openText', 'textLineLimit'], { messageTextParts: realTextParts() })
  const opened = []; let titleEnd = 10
  page.historyContent = false; page.textSelectable = false; page.bubbleStyle = true
  page.model = { message: { messageType: 100 }, multiLine: { title: 'T'.repeat(100), body: 'short' } }
  page.titleTextController = { getLayoutManager: () => ({ getLineCount: () => 2, getLineMetrics: () => ({ endIndex: titleEnd }) }) }
  page.bodyTextController = { getLayoutManager: () => ({ getLineCount: () => 1, getLineMetrics: () => ({ endIndex: 5 }) }) }
  page.onOpen = model => opened.push(model)
  page.titleText(page.model.multiLine.title)
  assert.equal(calls.find(([name]) => name === 'maxLines')[1], 2)
  assert.equal(calls.find(([name]) => name === 'text')[2].controller, page.titleTextController)
  calls.find(([name]) => name === 'onClick')[1](); assert.equal(opened[0], page.model)
  page.openText(); assert.equal(opened.length, 1, 'short body itself does not open detail')
  titleEnd = 100; page.openText(true); assert.equal(opened.length, 1, 'an untruncated title does not navigate')
  calls.length = 0; page.historyContent = true; page.textSelectable = true
  page.titleText(page.model.multiLine.title)
  assert.equal(calls.find(([name]) => name === 'maxLines')[1], 2147483647)
  assert.equal(calls.find(([name]) => name === 'copyOption')[1], 1)
})

test('media quote keeps the thumbnail below its author and preserves a compact video play overlay', () => {
 const quote=fs.readFileSync(path.join(root,'view/MessageQuote.ets'),'utf8')
 const sent=quote.slice(quote.indexOf('  private sentQuote()'),quote.indexOf('  @Builder\n  private composerQuote()'))
 assert.ok(sent.indexOf('this.model.senderName') < sent.indexOf('mediaWidth: 32'))
 assert.match(sent, /mediaWidth: 32, mediaHeight: 32, cornerRadius: 8, quoted: true/); assert.match(sent, /compactOverlay: true/)
 assert.doesNotMatch(sent, /videoOverlay: false/)
 assert.match(sent, /this.hasThumbnail\(\) \? 64 : 40/)
 const media=fs.readFileSync(path.join(root,'view/MessageMedia.ets'),'utf8')
 assert.match(media, /if \(!this.compactOverlay\)/)
})
