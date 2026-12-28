const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

const media = path.join(__dirname, '../../chat_core_os/src/main/resources/base/media')
const icon = name => fs.readFileSync(path.join(media, name), 'utf8')

test('file icon assets come from the supplied SVG: colored Word/Excel/PowerPoint/PDF/TXT and one gray fallback', () => {
  const word = icon('os_file_word.svg'), excel = icon('os_file_excel.svg'), ppt = icon('os_file_ppt.svg')
  const pdf = icon('os_file_pdf.svg'), txt = icon('os_file_text.svg'), gray = icon('os_file.svg')
  assert.match(word, /#3F9AFF[^]*#218AFF[^]*#0078FF[^]*#1861DF/)
  assert.match(word, /M22\.3184 1156\.38/)
  assert.match(excel, /#0EBC00[^]*#0CB000[^]*#0CA101[^]*#0A8F00/)
  assert.match(excel, /M19\.752 669\.383/)
  assert.match(ppt, /#FFC26B[^]*#FFAF3E[^]*#FF9F18[^]*#FF9500/)
  assert.match(ppt, /M20\.882 409\.383/)
  assert.match(pdf, /#FD7D60[^]*#F07053[^]*#E76445[^]*#DF583A/)
  assert.match(pdf, /M27\.9193 339\.836/)
  assert.match(txt, /#8483E3[^]*#5C5AD0[^]*#3D3AD0[^]*#211ED8/)
  assert.match(txt, /M24\.6712 1221\.38/)
  assert.match(gray, /#BBBBBB[^]*#999999[^]*#777777[^]*#555555/)
  assert.match(gray, /M23 1279L21 1281\.5L23 1284/)
  for (const name of ['os_file_image.svg', 'os_file_video.svg', 'os_file_audio.svg', 'os_file_archive.svg']) {
    assert.equal(icon(name), gray, `${name} must use the single gray fallback icon`)
  }
})

test('every file-message icon surface goes through the allowed mapping', () => {
  const root = path.join(__dirname, '../src/main/ets')
  const sources = [
    fs.readFileSync(path.join(root, 'view/MessageBody.ets'), 'utf8'),
    fs.readFileSync(path.join(root, 'pages/SharedFilesPage.ets'), 'utf8'),
    fs.readFileSync(path.join(root, 'pages/MessageSearchPage.ets'), 'utf8')
  ]
  for (const source of sources) {
    assert.match(source, /fileMessageIcon\(/)
    assert.doesNotMatch(source, /app\.media\.os_file_image/)
    assert.doesNotMatch(source, /app\.media\.os_file_video/)
    assert.doesNotMatch(source, /app\.media\.os_file_audio/)
    assert.doesNotMatch(source, /app\.media\.os_file_archive/)
  }
})
