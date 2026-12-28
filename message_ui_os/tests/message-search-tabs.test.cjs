const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path')
const { harness, message } = require('./state-harness.cjs')

function page(items, hasMore, nextPageToken) {
  return { items: [{ conversationId: 'p2p:peer', messages: items }], hasMore: hasMore, nextPageToken: nextPageToken }
}

test('local file search loads the first page and appends the next page without duplicates', async () => {
  const h = harness()
  const state = h.state
  await new Promise(resolve => setImmediate(resolve))
  const session = state.session('p2p:peer')
  const calls = []
  h.sdk.messageService.searchLocalMessages = async (params) => {
    calls.push(params.pageToken)
    if (params.pageToken === '') {
      return page([message({ messageClientId: 'f1', messageType: 6, attachment: { name: 'one.docx' }, createTime: 200 })], true, 'files-next')
    }
    return page([message({ messageClientId: 'f2', messageType: 6, attachment: { name: 'two.pdf' }, createTime: 100 })], false, '')
  }
  await state.searchLocalFiles(session)
  assert.deepEqual(Array.from(session.files.map(item => item.message.messageClientId)), ['f1'])
  assert.equal(session.filesHasMore, true)
  assert.equal(session.filesLoadingMore, false)
  await state.loadMoreLocalFiles(session)
  assert.deepEqual(Array.from(session.files.map(item => item.message.messageClientId)), ['f1', 'f2'])
  assert.equal(session.filesHasMore, false)
  assert.deepEqual(calls, ['', 'files-next'])
})

test('local media search pages through images and videos', async () => {
  const h = harness()
  const state = h.state
  await new Promise(resolve => setImmediate(resolve))
  const session = state.session('p2p:peer')
  h.sdk.messageService.searchLocalMessages = async (params) => {
    if (params.pageToken === '') {
      return page([message({ messageClientId: 'i1', messageType: 1, attachment: { name: 'one.jpg' }, createTime: 200 })], true, 'media-next')
    }
    return page([message({ messageClientId: 'v1', messageType: 3, attachment: { name: 'two.mp4' }, createTime: 100 })], false, '')
  }
  await state.searchLocalMedia(session)
  assert.deepEqual(Array.from(session.media.map(item => item.message.messageClientId)), ['i1'])
  assert.equal(session.mediaHasMore, true)
  await state.loadMoreLocalMedia(session)
  assert.deepEqual(Array.from(session.media.map(item => item.message.messageClientId)), ['i1', 'v1'])
  assert.equal(session.mediaHasMore, false)
})

test('message text search loads additional pages for the current query', async () => {
  const h = harness()
  const state = h.state
  await new Promise(resolve => setImmediate(resolve))
  const session = state.session('p2p:peer')
  session.searchText = 'hello'
  h.sdk.messageService.searchLocalMessages = async (params) => {
    if (params.pageToken === '') {
      return page([message({ messageClientId: 'm1', text: 'hello one', createTime: 200 })], true, 'text-next')
    }
    return page([message({ messageClientId: 'm2', text: 'hello two', createTime: 100 })], false, '')
  }
  await state.searchText(session)
  assert.deepEqual(Array.from(session.searchResults.map(item => item.message.messageClientId)), ['m1'])
  assert.equal(session.searchHasMore, true)
  await state.loadMoreSearchText(session)
  assert.deepEqual(Array.from(session.searchResults.map(item => item.message.messageClientId)), ['m1', 'm2'])
  assert.equal(session.searchHasMore, false)
})

test('message search page keeps only Messages, Files and Photos/Videos with design assets', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessageSearchPage.ets'), 'utf8')
  for (const key of ['os_msg_search_tab_messages', 'os_msg_search_tab_files', 'os_msg_search_tab_media']) {
    assert.ok(source.includes(key), 'missing tab ' + key)
  }
  assert.ok(!source.includes('os_msg_search_tab_documents'))
  assert.ok(!source.includes('os_msg_search_tab_links'))
  assert.ok(!source.includes('searchLocalLinks'))
  assert.ok(!source.includes('os_search_link'))
  assert.match(source, /matchingFiles\(this\.session, this\.session\.searchText\)/, 'Documents filters loaded files in memory')
  assert.match(source, /app\.media\.os_search_empty/)
  assert.ok(!source.includes('os_search_file_icon'), 'unknown file types use the generic file icon, not a text badge')
  assert.ok(!source.includes('fileBadge'), 'file extension text badges are removed')
  assert.match(source, /fileMessageIcon\(this\.fileName\(model\), model\.file\?\.ext\)/)
  assert.ok(!source.includes('os_file_image'))
  assert.ok(!source.includes('os_file_video'))
  assert.ok(!source.includes('os_file_audio'))
  assert.ok(!source.includes('os_file_archive'))
  assert.match(source, /OsSearchName\(\{ name: this\.fileName\(model\), query: this\.session\.searchText/)
  assert.match(source, /os_msg_no_results/)
  assert.match(source, /os_msg_search_empty/)
  assert.match(source, /columnsTemplate\('1fr 1fr 1fr 1fr'\)\.columnsGap\(2\)\.rowsGap\(2\)/)
  assert.match(source, /cornerRadius: 2/)
  assert.match(source, /loadMoreSearchText/)
  assert.match(source, /loadMoreLocalFiles/)
  assert.match(source, /loadMoreLocalMedia/)
  assert.match(source, /onReachEnd/)
  assert.match(source, /placeholder: \$r\('app\.string\.os_search'\)/)
  assert.match(source, /bindContextMenu\(this\.locateMenu\(model\), ResponseType\.LongPress\)/)
  assert.ok((source.match(/bindContextMenu\(/g) || []).length >= 2)
  assert.ok(!source.includes('LocateMessageSheet'))
  assert.ok(!source.includes("constraintSize({ maxWidth: '80%' })"))
})

test('Documents filters loaded file names case-insensitively and pages until a match is found', async () => {
  const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
  const vm = require('node:vm')
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessageSearchPage.ets'), 'utf8')
  const methods = source.slice(source.indexOf('  private fileName('), source.indexOf('  private mediaItems(')) +
    source.slice(source.indexOf('  private snippetValue('), source.indexOf('  @Monitor'))
  const context = { exports: {} }
  vm.runInNewContext(ts.transpileModule(`export class Page { session; state; ${methods} }`, {
    compilerOptions: { target: 9, module: 1 }
  }).outputText, context)
  const page = new context.exports.Page()
  const file = (id, name) => ({ message: { messageType: 6 }, file: { name } })
  page.session = { searchText: 'do', files: [file('one', 'Test Document.docx'), file('two', 'PowerPoint.ppt')],
    filesHasMore: false, filesLoadingMore: false }
  assert.deepEqual(Array.from(page.files().map(model => model.file.name)), ['Test Document.docx'])
  page.session.searchText = ''
  assert.deepEqual(Array.from(page.files().map(model => model.file.name)), ['Test Document.docx', 'PowerPoint.ppt'])
  let loads = 0
  page.state = { loadMoreLocalFiles: async session => {
    loads++
    session.files = session.files.concat([file('three', 'Target.pdf')])
    session.filesHasMore = false
  } }
  page.session = { searchText: 'target', files: [file('one', 'Test Document.docx')], filesHasMore: true, filesLoadingMore: false }
  await page.ensureFileMatches()
  assert.equal(loads, 1)
  assert.deepEqual(Array.from(page.files().map(model => model.file.name)), ['Target.pdf'])
})

test('message snippets center around the keyword with ellipses for the single-line result row', () => {
  const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
  const vm = require('node:vm')
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/MessageSearchPage.ets'), 'utf8')
  const method = source.slice(source.indexOf('  private snippetValue('), source.indexOf('  @Monitor'))
  const context = { exports: {} }
  vm.runInNewContext(ts.transpileModule(`export class Page { session; ${method} }`, {
    compilerOptions: { target: 9, module: 1 }
  }).outputText, context)
  const page = new context.exports.Page()
  page.session = { searchText: 'We' }
  const text = 'Hello there, could we revisit the design guidelines for the better experience tomorrow'
  const snippet = page.snippetValue(text)
  assert.match(snippet, /^\.\.\./)
  assert.match(snippet, /\.\.\.$/)
  assert.ok(snippet.toLowerCase().includes('we'))
})

test('only Word, Excel, PowerPoint, PDF, and TXT file messages use colored icons; every other type uses the generic gray icon', () => {
  const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
  const vm = require('node:vm')
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/logic/FileTypeIcon.ts'), 'utf8')
  const context = { exports: {}, $r: key => key }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: 9, module: 1 } }).outputText, context)
  const icon = (name, ext) => context.exports.fileMessageIcon(name, ext)
  for (const [name, expected] of [
    ['a.doc', 'app.media.os_file_word'], ['a.docx', 'app.media.os_file_word'], ['a.docm', 'app.media.os_file_word'],
    ['a.xls', 'app.media.os_file_excel'], ['a.xlsx', 'app.media.os_file_excel'], ['a.xlsm', 'app.media.os_file_excel'],
    ['a.ppt', 'app.media.os_file_ppt'], ['a.pptx', 'app.media.os_file_ppt'], ['a.pptm', 'app.media.os_file_ppt'],
    ['a.pdf', 'app.media.os_file_pdf'], ['a.PDF', 'app.media.os_file_pdf'], ['a.txt', 'app.media.os_file_text']
  ]) assert.equal(icon(name), expected, name)
  for (const name of ['photo.png', 'clip.mp4', 'voice.mp3', 'pack.zip', 'note.md', 'data.json', 'sheet.csv', 'unknown.xyz', 'noextension']) {
    assert.equal(icon(name), 'app.media.os_file', name)
  }
  assert.equal(icon('', 'pdf'), 'app.media.os_file_pdf')
  assert.equal(icon('', 'PNG'), 'app.media.os_file')
})
