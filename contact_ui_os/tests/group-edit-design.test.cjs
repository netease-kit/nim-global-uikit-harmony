const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')
const root = path.resolve(__dirname, '../..')
const read = file => fs.readFileSync(path.join(root, file), 'utf8')

test('group name and description edit pages use centered Edit titles with a dark Done pill', () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  assert.match(page, /os_group_edit_name/)
  assert.match(page, /os_group_edit_description/)
  assert.match(page, /centered: this\.kind === 'members' \|\| this\.groupTextEdit\(\) \|\| this\.kind === 'managers'/)
  assert.match(page, /solidAction: this\.groupTextEdit\(\) \|\| \(this\.kind === 'managers' && this\.mode === 'select'\)/)
  assert.match(page, /titleSize: this\.groupTextEdit\(\) \|\| this\.kind === 'managers' \? 16 : 14/)
  assert.match(page, /this\.groupTextEdit\(\) \|\|\s*\(this\.kind === 'managers' && this\.mode === 'select'\)\) \? \$r\('app\.string\.os_done'\)/)
  const header = read('chat_core_os/src/main/ets/view/OsDestinationHeader.ets')
  assert.match(header, /@Param solidAction: boolean = false/)
  assert.match(header, /Button\(this\.actionText\)\.fontSize\(16\)[^]*?backgroundColor\(Color\.Transparent\)\.backgroundBlurStyle\(BlurStyle\.Thin\)/)
  assert.match(header, /os_chat_nav_top[^]*?os_chat_nav_bottom[^]*?os_chat_nav_border/)
  assert.ok(!header.includes('os_solid_action_background'))
})

test('group name, description, and nickname edit pages use title-free inputs with Done in the header', () => {
  const page = read('contact_ui_os/src/main/ets/pages/TeamPages.ets')
  const field = page.slice(page.indexOf('  @Builder private groupTextField()'), page.indexOf('  @Builder private formContent()'))
  assert.ok(field.length > 0)
  assert.match(page, /private groupTextEdit\(\): boolean \{\s*return this\.kind === 'edit'/)
  assert.match(field, /TextInput\(\{ text: this\.draft, placeholder: this\.field === 'name' \? \$r\('app\.string\.os_group_name'\) : \$r\('app\.string\.os_my_group_nick'\) \}\)/)
  assert.match(field, /\.height\(40\)\.fontSize\(16\)/)
  assert.match(field, /\.borderRadius\(20\)/)
  assert.match(field, /\.maxLength\(30\)/)
  assert.match(field, /TextArea\(\{ text: this\.draft, placeholder: \$r\('app\.string\.os_group_intro'\) \}\)/)
  assert.match(field, /\.height\(100\)\.fontSize\(16\)\.lineHeight\(24\)/)
  assert.match(field, /\.maxLength\(100\)/)
  assert.match(field, /\.defaultFocus\(true\)/)
  assert.match(page, /@Builder private clearDraftButton\(\)/)
  assert.match(page, /accessibilityText\(\$r\('app\.string\.os_clear_input'\)\)/)
  assert.match(page, /onClick\(\(\) => \{ this\.draft = '' \}\)/)
  assert.match(page, /Text\(`\$\{this\.draft\.length\}\/\$\{limit\}`\)/)
  assert.ok(page.includes('`${this.draft.length}/${limit}`'))
  assert.match(page, /if \(this\.groupTextEdit\(\)\) \{ this\.groupTextField\(\) \}/)
})

test('the new edit-title copy exists in all three languages', () => {
  const expected = {
    base: ['Edit Name', 'Edit Description', 'Clear input'],
    zh_CN: ['编辑名称', '编辑描述', '清空输入'],
    ar: ['تعديل الاسم', 'تعديل الوصف', 'مسح الإدخال']
  }
  for (const [language, [name, description, clear]] of Object.entries(expected)) {
    const strings = JSON.parse(read(`chat_core_os/src/main/resources/${language}/element/string.json`)).string
    const value = key => strings.find(item => item.name === key)?.value
    assert.equal(value('os_group_edit_name'), name, language)
    assert.equal(value('os_group_edit_description'), description, language)
    assert.equal(value('os_clear_input'), clear, language)
  }
})
