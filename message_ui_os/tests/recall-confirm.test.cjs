const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')

test('chat recall asks for confirmation before recalling and cancel does nothing', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MessageActions.ets'), 'utf8')
  assert.match(source, /if \(this\.recallAllowed\(\)\)[\s\S]*?\(\) => this\.confirmRecall\(\)/)
  const start = source.indexOf('  private confirmRecall('), end = source.indexOf('\n  }', start)
  assert.ok(start >= 0 && end > start)
  const sandbox = { exports: {}, $r: key => key }
  let options
  sandbox.AlertDialog = { show: value => { options = value } }
  vm.runInNewContext(ts.transpileModule('class Actions { ' + source.slice(start, end + 4).replace(/private\s+/, '') + ' }; exports.method = Actions.prototype.confirmRecall',
    { compilerOptions: { target: 9, module: 1 } }).outputText, sandbox)
  const calls = []
  const actions = {}
  actions.session = { closeMenu: () => calls.push('close') }
  actions.state = { recallMessage: (...args) => calls.push(['recall', args[0], args[1]]) }
  actions.model = { messageClientId: 'm' }
  sandbox.exports.method.call(actions)
  assert.deepEqual(calls, ['close'])
  assert.equal(options.title, 'app.string.os_msg_recall_title')
  assert.equal(options.message, 'app.string.os_msg_recall_confirm')
  assert.equal(options.primaryButton.value, 'app.string.os_cancel')
  assert.equal(options.secondaryButton.value, 'app.string.os_msg_unsend')
  options.primaryButton.action()
  assert.deepEqual(calls, ['close'])
  options.secondaryButton.action()
  assert.deepEqual(calls, ['close', ['recall', actions.session, actions.model]])
})

test('recall confirmation strings exist in all languages', () => {
  const expected = {
    base: { os_msg_recall_title: 'Recall Message', os_msg_recall_confirm: 'Are you sure you want to recall this message?' },
    zh_CN: { os_msg_recall_title: '撤回消息', os_msg_recall_confirm: '确定要撤回这条消息吗？' },
    ar: { os_msg_recall_title: 'سحب الرسالة', os_msg_recall_confirm: 'هل أنت متأكد من سحب هذه الرسالة؟' }
  }
  for (const [language, values] of Object.entries(expected)) {
    const strings = JSON.parse(fs.readFileSync(path.join(__dirname, `../../chat_core_os/src/main/resources/${language}/element/string.json`), 'utf8')).string
    for (const [key, value] of Object.entries(values)) {
      assert.equal(strings.find(item => item.name === key)?.value, value, `${language}:${key}`)
    }
  }
})
