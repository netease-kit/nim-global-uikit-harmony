const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const types = { TEXT: 0, IMAGE: 1, AUDIO: 2, VIDEO: 3, LOCATION: 4, NOTIFICATION: 5, FILE: 6, TIPS: 10, CALL: 12, CUSTOM: 100 }
const c = { exports: {}, $r: key => key, require: () => ({ V2NIMMessageType: Object.fromEntries(Object.entries(types).map(([k,v]) => ['V2NIM_MESSAGE_TYPE_'+k,v])), V2NIMLastMessageState: { V2NIM_MESSAGE_STATUS_REVOKE: 1 } }) }
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets/model/ConversationSummary.ets'), 'utf8'), { compilerOptions: { target: 9, module: 1 } }).outputText, c)
const summary = c.exports.conversationSummary
const custom = (raw, text = '') => summary({ messageType: 100, attachment: { raw }, text })
test('no last message stays empty; text uses its first line without changing the SDK object', () => {
 assert.equal(summary(), '')
 const original = { messageType: 0, text: 'first\nsecond' }; assert.equal(summary(original), 'first'); assert.equal(original.text, 'first\nsecond')
 assert.equal(summary({ messageType: 0 }), '')
})
test('media, notification and tips have explicit localized types regardless of their incidental text', () => {
 for (const [messageType, key] of [[1,'os_photo'],[2,'os_voice'],[3,'os_video'],[4,'os_location'],[5,'os_conversation_notification'],[6,'os_file'],[10,'os_conversation_tip']]) {
  assert.equal(summary({ messageType, text: 'incidental transport text' }), 'app.string.'+key)
 }
})
test('call previews distinguish audio and video as domestic nimkit does', () => {
 assert.equal(summary({ messageType: 12, attachment: { type: 1 } }), 'app.string.os_msg_voice_call')
 assert.equal(summary({ messageType: 12, attachment: { type: 2 } }), 'app.string.os_msg_video_call')
 assert.equal(summary({ messageType: 12 }), 'app.string.os_msg_unsupported')
})
test('merged 101 is Chat history; multiline 102 prioritizes title then body and permits title-only', () => {
 assert.equal(custom(JSON.stringify({type:101,data:{sessionName:'peer'}})), 'app.string.os_msg_chat_history')
 for (const [data, expected] of [[{title:'title',body:'body'},'title'],[{title:'title'},'title'],[{title:'',body:'body'},'body'],[{body:'body'},'body'],[{title:3,body:'body'},'body'],[{},'']]) {
  assert.equal(custom(JSON.stringify({type:102,data})),expected)
 }
})
test('unknown or malformed custom payloads retain SDK text then use unsupported fallback', () => {
 for (const raw of ['{broken','null','[]',JSON.stringify({type:999}),JSON.stringify({type:102})]) {
  assert.equal(custom(raw,'customer summary'),'customer summary')
  assert.equal(custom(raw),'app.string.os_msg_unsupported')
 }
})
test('recalled state takes precedence over the original message type', () => {
 assert.equal(summary({messageType:1,lastMessageState:1,text:'was recalled'}),'was recalled')
 assert.equal(summary({messageType:1,lastMessageState:1}),'app.string.os_msg_recalled')
})
