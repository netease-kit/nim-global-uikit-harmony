const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.join(__dirname, '../src/main/ets')
function load(file, requireFn = () => ({})) {
  const context = { exports: {}, Date, require: requireFn, $r: (name, ...params) => ({ name, params }) }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { target: 9, module: 1 }
  }).outputText, context)
  return context.exports
}
const coreRoot = path.join(__dirname, '../../chat_core_os/src/main/ets/utils')
const localization = { intl: { DateTimeFormat: Intl.DateTimeFormat, RelativeTimeFormat: Intl.RelativeTimeFormat } }
const core = Object.assign(load(path.join(coreRoot, 'OsDisplay.ets'), () => localization),
  load(path.join(coreRoot, 'OsIdentity.ets')))
function presentation() {
  return load(path.join(root, 'logic/MessagePinPresentation.ets'), name =>
    name === '@kit.LocalizationKit' ? localization : core)
}

test('Pinned dates follow the chat timestamp format and rules', () => {
  const time = new Date(2026, 11, 12, 10, 37).getTime()
  const format = presentation().messagePinDate
  const messagePinDate = (value, language) => format(value, language, time)
  assert.equal(messagePinDate(time, 'en'), '10:37')
  assert.equal(messagePinDate(new Date(2026, 11, 12, 0, 7).getTime(), 'en'), '00:07')
  assert.equal(messagePinDate(new Date(2026, 11, 12, 12, 7).getTime(), 'en'), '12:07')
  assert.equal(messagePinDate(time, 'fr'), '10:37')
  assert.equal(messagePinDate(time, 'zh-CN'), '10:37')
  assert.equal(messagePinDate(time, 'ar'), '10:37')
  for (const invalid of [0, -1, NaN, Infinity, 9e20]) assert.equal(messagePinDate(invalid, 'en'), '')
})

test('Pinned sender is the original sender with Core identity precedence, never the pin operator', () => {
  const { messagePinSender } = presentation()
  const user = { accountId: 'sender', name: 'Original', avatar: 'avatar' }
  const friend = { accountId: 'sender', alias: 'Alias', userProfile: user }
  const model = { message: { senderId: 'sender', isSelf: false }, sender: user, senderFriend: friend,
    senderMember: { teamNick: 'Group Nick' } }
  const item = { operatorId: 'operator', messageRefer: { senderId: 'sender' } }
  const sender = messagePinSender(item, model, [{ accountId: 'operator', name: 'Wrong' }], [])
  assert.equal(sender.accountId, 'sender'); assert.equal(sender.name, 'Alias')
  assert.equal(sender.avatar, 'avatar'); assert.equal(sender.avatarName, 'Original')
  assert.equal(model.sender, user); assert.equal(model.senderFriend, friend)
  assert.equal(messagePinSender(item, undefined, [user], [friend]).name, 'Alias')
  assert.equal(messagePinSender(item, undefined, [], []).name, 'sender')
  model.message.isSelf = true
  assert.equal(messagePinSender(item, model, [], []).name, 'Group Nick')
})

test('historical group Pins use native cached members with alias and self precedence', () => {
  const { messagePinSender } = presentation()
  const pin = { messageRefer: { senderId: 'sender' } }, user = { accountId: 'sender', name: 'Profile' }
  const member = { accountId: 'sender', teamNick: 'Group Nick' }
  const model = { message: { senderId: 'sender', isSelf: false } }
  assert.equal(messagePinSender(pin, model, [user], [], [member]).name, 'Group Nick')
  const friend = { accountId: 'sender', alias: 'Friend Alias' }
  assert.equal(messagePinSender(pin, model, [user], [friend], [member]).name, 'Friend Alias')
  model.message.isSelf = true
  assert.equal(messagePinSender(pin, model, [user], [friend], [member]).name, 'Group Nick')
  model.senderMember = { accountId: 'sender', teamNick: 'Live Chat Nick' }
  assert.equal(messagePinSender(pin, model, [user], [], [member]).name, 'Live Chat Nick')
  model.senderMember = undefined
  assert.equal(messagePinSender(pin, model, [user], [], []).name, 'Profile')
})

test('Pinned dates keep chat relative-day and cross-year rules', () => {
  const { messagePinDate } = presentation(), now = new Date(2026, 0, 1, 0, 1).getTime()
  const lastYear = new Date(2025, 11, 31, 23, 59).getTime()
  assert.equal(messagePinDate(lastYear, 'en', now), 'Yesterday 23:59')
  assert.equal(messagePinDate(lastYear, 'ar', now), 'أمس 23:59')
  assert.equal(messagePinDate(lastYear, 'zh-CN', now), '2025-12-31 23:59')
  assert.equal(messagePinDate(new Date(2026, 11, 12, 10, 37).getTime(), 'en', now), 'Dec 12 10:37')
})

test('Pinned previews preserve message text and use translated labels for native media types', () => {
  const { messagePinPreview } = presentation()
  const text = 'first\nsecond\nthird\nfourth'
  assert.equal(messagePinPreview({ message: { messageType: 0, text } }), text)
  assert.equal(messagePinPreview({ message: { messageType: 100 }, multiLine: {}, copyText: text }), text)
  for (const [messageType, name] of [[1, 'photo'], [3, 'video'], [4, 'location'], [6, 'file']]) {
    assert.equal(messagePinPreview({ message: { messageType } }).name, `app.string.os_msg_${name}`)
  }
  assert.equal(messagePinPreview({ message: { messageType: 6 }, file: { name: 'report.pdf' } }), 'report.pdf')
  const voice = messagePinPreview({ message: { messageType: 2 }, duration: 37 })
  assert.equal(voice.name, 'app.string.os_msg_voice_history'); assert.equal(voice.params[0], '37')
  assert.equal(messagePinPreview({ message: { messageType: 12 }, call: { type: 2 } }).name, 'app.string.os_msg_video_call')
  assert.equal(messagePinPreview(undefined).name, 'app.string.os_msg_pin_unavailable')
})
