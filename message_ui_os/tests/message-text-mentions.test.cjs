const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const context = { exports: {}, require: name => name.includes('chat_core_os') ? {
  OsEmojiCatalog: { tokens: () => ['[大笑]', '💯'],
    fromToken: token => token === '[大笑]' ? { index: 1, token } : token === '💯' ? { index: 1, token } : undefined }
} : {} }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,
  '../src/main/ets/logic/MessageText.ets'), 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, context)
const { messageTextParts } = context.exports
const extension = (text, start = 0, end = text.length - 1, broken = false) => JSON.stringify({
  yxAitMsg: { peer: { accountId: 'peer', text, segments: [{ start, end, broken }] } }
})
const mentions = parts => Array.from(parts.filter(p => p.mention), p => p.text)
test('a protocol mention includes the complete name with spaces and preserves all source characters', () => {
  const text = 'Hi @John Doe hello'
  const parts = messageTextParts(text, extension('@John Doe ', 3, 12))
  assert.deepEqual(mentions(parts), ['@John Doe '])
  assert.equal(parts.map(p => p.text).join(''), text)
})
test('ordinary at signs without a valid mention protocol remain ordinary text', () => {
  for (const ext of [undefined, '{', '{}', extension('@Different ', 0, 10), extension('@Amy ', 0, 4, true)]) {
    assert.deepEqual(mentions(messageTextParts('@Amy hello a@b.example', ext)), [])
  }
})
test('legacy exclusive end and exact inclusive end display the same original mention text', () => {
  const text = '@Amy next'
  assert.deepEqual(mentions(messageTextParts(text, extension('@Amy ', 0, 4))), ['@Amy '])
  assert.deepEqual(mentions(messageTextParts(text, extension('@Amy', 0, 4))), ['@Amy '])
})
test('multiple targets including all, Arabic names and duplicate ranges remain ordered without duplicate text', () => {
  const text = '@All @أحمد علي done'
  const ext = JSON.stringify({ yxAitMsg: {
    peer: { text: '@أحمد علي ', segments: [{ start: 5, end: 14, broken: false }, { start: 5, end: 14, broken: false }] },
    ait_all: { text: '@All ', segments: [{ start: 0, end: 4, broken: false }] }
  } })
  const parts = messageTextParts(text, ext)
  assert.deepEqual(mentions(parts), ['@All ', '@أحمد علي '])
  assert.equal(parts.map(p => p.text).join(''), text)
})
test('emoji and links outside protocol mentions keep both legacy and unified emoji tokens', () => {
  const text = '@John Doe [大笑] 💯 https://example.com'
  const parts = messageTextParts(text, extension('@John Doe '))
  assert.deepEqual(Array.from(parts.filter(p => p.emoji), p => p.text), ['[大笑]', '💯'])
  assert.equal(parts.find(p => p.link)?.text, 'https://example.com')
  assert.equal(parts.map(p => p.text).join(''), text)
})
test('invalid ranges cannot consume or reorder original text', () => {
  const text = '@Amy hello'
  for (const range of [{ start: -1, end: 4 }, { start: 0.5, end: 4 }, { start: 5, end: 2 }, { start: 0, end: 999 }]) {
    const parts = messageTextParts(text, JSON.stringify({ yxAitMsg: { peer: { text: '@Amy ', segments: [range] } } }))
    assert.deepEqual(mentions(parts), [])
    assert.equal(parts.map(p => p.text).join(''), text)
  }
})
