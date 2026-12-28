const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('every non-composer input exposes a one-click clear button', () => {
  const chatCore = read('chat_core_os/Index.ets')
  assert.match(chatCore, /export \{ OsInputClearButton \}/)
  const clear = read('chat_core_os/src/main/ets/view/OsInputClearButton.ets')
  assert.match(clear, /accessibilityText\(\$r\('app\.string\.os_clear_input'\)\)/)
  assert.match(clear, /onClick\(\(\) => this\.onClear\(\)\)/)
  const contact = read('contact_ui_os/src/main/ets/view/ContactWidgets.ets')
  assert.match(contact, /OsInputClearButton\(\{ active: this\.value\.length > 0, onClear: \(\) => this\.onChange\(''\) \}\)/)
  const create = read('contact_ui_os/src/main/ets/pages/CreateTeamPage.ets')
  assert.match(create, /OsInputClearButton\(\{ active: this\.groupName\.length > 0, onClear: \(\) => \{ this\.groupName = '' \} \}\)/)
  const forward = read('message_ui_os/src/main/ets/pages/ForwardSelectPage.ets')
  assert.match(forward, /OsInputClearButton\(\{ active: this\.note\.length > 0 && !this\.submitting, onClear: \(\) => \{ this\.note = '' \} \}\)/)
  const login = read('imkit_sample_os/src/main/ets/pages/LoginPages.ets')
  assert.match(login, /OsInputClearButton\(\{ active: this\.account\.length > 0, onClear: \(\) => \{ this\.account = '' \} \}\)/)
  assert.match(login, /OsInputClearButton\(\{ active: this\.password\.length > 0, onClear: \(\) => \{ this\.password = '' \} \}\)/)
  const group = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  assert.match(group, /clearDraftButton\(\)/)
  assert.match(group, /onClick\(\(\) => \{ this\.draft = '' \}\)/)
})

test('chat composer stays without the shared clear button', () => {
  const composer = read('message_ui_os/src/main/ets/view/ChatComposer.ets')
  assert.doesNotMatch(composer, /OsInputClearButton/)
})

test('all remaining text input surfaces have a clear affordance', () => {
  const files = [
    'contact_ui_os/src/main/ets/view/ContactWidgets.ets',
    'contact_ui_os/src/main/ets/pages/CreateTeamPage.ets',
    'contact_ui_os/src/main/ets/pages/TeamPages.ets',
    'message_ui_os/src/main/ets/pages/ForwardSelectPage.ets',
    'imkit_sample_os/src/main/ets/pages/LoginPages.ets',
    'chat_core_os/src/main/ets/view/OsSearchField.ets'
  ]
  for (const file of files) {
    const source = read(file)
    if (!/(TextInput|TextArea)\(/.test(source)) { continue }
    assert.ok(/OsInputClearButton|os_close|clearDraftButton|clearQuery/.test(source), file)
  }
})
