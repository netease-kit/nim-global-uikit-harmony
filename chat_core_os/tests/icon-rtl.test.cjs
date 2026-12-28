const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file = path.join(__dirname, '../src/main/ets/config/OsIconGlyphs.ets')
const context = { exports: {}, $r: name => ({ id: -1, params: [name] }) }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, context)
const glyphs = context.exports.OsIconGlyphs
const icon = name => ({ id: -1, params: [`app.media.${name}`] })

test('RTL mirrors the direction-semantic icon whitelist and leaves other icons unchanged', () => {
  for (const name of ['os_chat_back', 'os_chevron_end', 'os_contact_content_chevron_end', 'os_send', 'os_forward',
    'os_menu_forward', 'os_menu_reply', 'os_selection_forward', 'os_selection_merge', 'os_menu_unsend', 'os_logout']) {
    assert.equal(glyphs.mirrorsInRtl(icon(name)), true, name + ' should mirror in RTL')
  }
  for (const name of ['os_play', 'os_video_play_solid', 'os_pause', 'os_share', 'os_download', 'os_chevron_start', 'os_contact_content_chevron_start',
    'os_chat_back_rtl', 'os_search_field', 'os_clock']) {
    assert.equal(glyphs.mirrorsInRtl(icon(name)), false, name + ' must not mirror')
  }
})

test('the shared icon renderer applies the RTL mirror to the glyph transform only', () => {
  const renderer = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/OsIcon.ets'), 'utf8')
  assert.match(renderer, /private mirrored\(\): boolean \{[\s\S]*this\.ui\.direction === Direction\.Rtl && OsIconGlyphs\.mirrorsInRtl\(this\.source\)/)
  assert.equal((renderer.match(/\.scale\(\{ x: this\.mirrored\(\) \? -1 : 1, y: 1 \}\)/g) || []).length, 2)
})
function etsFiles(dir, result = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name === 'oh_modules' || entry.name === 'build') continue
    const full = path.join(dir, entry.name)
    if (entry.isDirectory()) etsFiles(full, result)
    else if (entry.name.endsWith('.ets')) result.push(full)
  }
  return result
}

test('UI sources use the shared mirroring policy instead of ad hoc RTL icon variants', () => {
  const root = path.join(__dirname, '../..')
  for (const file of etsFiles(root)) {
    if (file.endsWith(path.join('config', 'OsIconGlyphs.ets'))) continue
    const source = fs.readFileSync(file, 'utf8')
    for (const legacy of ['os_chat_back_rtl', 'os_chevron_start', 'os_contact_content_chevron_start']) {
      assert.ok(!source.includes(legacy), `${path.relative(root, file)} must not select ${legacy} manually`)
    }
  }
})
