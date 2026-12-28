const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')
const { harness, message } = require('./state-harness.cjs')
const tick = () => new Promise(resolve => setImmediate(resolve))
function fill(h, s) {
 s.inputAllowed = true
 s.updateDraft('[大笑]@Am'); s.cursorPosition = s.draft.length; s.insertMention('amy', 'Amy')
 s.reply = new h.MessageModel(message()); s.panel = 2
}
function empty(s) {
 assert.equal(s.draft, ''); assert.equal(s.mentions.length, 0); assert.equal(s.cursorPosition, 0)
 assert.equal(s.reply, undefined); assert.equal(s.panel, 0); assert.equal(s.mentionStart, -1)
}
test('leaving a chat drops all input including emoji, @, reply and panel without removing history', () => {
 const h=harness(),s=h.state.session('p2p:peer');fill(h,s)
 const model=new h.MessageModel(message());s.messages=[model];const revision=s.draftRevision
 h.state.closeChat(s);empty(s);assert.equal(s.messages[0],model);assert.ok(s.draftRevision>revision)
 assert.equal(h.state.session('p2p:peer'),s);empty(h.state.session('p2p:peer'))
})
test('fresh destination entry clears an already cached session even if its old close callback never ran',async()=>{
 const h=harness(),s=h.state.session('p2p:peer');fill(h,s)
 assert.equal(typeof h.state.enterChat,'function');await h.state.enterChat(s);empty(s)
})
test('old persisted drafts are discarded instead of restored after restart',async()=>{
 const calls=[],stored=JSON.stringify({text:'[大笑]@Amy ',mentions:[{accountId:'amy',start:4,end:9,token:'@Amy '}]})
 const preferences={getPreferencesSync:()=>({getSync:()=>stored}),deletePreferences:async(_ctx,options)=>calls.push(options.name)}
 const h=harness({context:{},preferences});const s=h.state.session('p2p:peer');empty(s);await tick()
 assert.deepEqual(calls,['novachat_message_drafts'])
})
test('history retry and a temporary hide/show do not erase the input currently being edited',async()=>{
 const h=harness(),s=h.state.session('p2p:peer');await h.state.openChat(s);fill(h,s)
 const text=s.draft,reply=s.reply;h.state.setVisible(s,false);h.state.setVisible(s,true);await h.state.openChat(s)
 assert.equal(s.draft,text);assert.equal(s.reply,reply);assert.equal(s.mentions[0].accountId,'amy')
})
test('closing one chat leaves another active session input untouched',()=>{
 const h=harness(),a=h.state.session('p2p:peer'),b=h.state.session('p2p:other');fill(h,a);fill(h,b)
 const text=b.draft;h.state.closeChat(a);empty(a);assert.equal(b.draft,text);assert.equal(b.mentions.length,1)
})
test('a late send completion cannot erase the same text typed after leaving and reopening',async()=>{
 const h=harness(),s=h.state.session('p2p:peer');await h.state.openChat(s);s.updateDraft('same')
 let complete;h.sdk.messageService.sendMessage=async native=>new Promise(resolve=>{complete=()=>resolve({message:native})})
 const sending=h.state.sendText(s);await tick();h.state.closeChat(s);await h.state.enterChat(s);s.updateDraft('same')
 complete();assert.equal(await sending,true);assert.equal(s.draft,'same')
})
test('the destination uses a fresh input entry while load retry keeps its existing editor',()=>{
 const page=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/ChatPage.ets'),'utf8')
 const entry=page.slice(page.indexOf('.onReady((context:'),page.indexOf('}).onShown(',page.indexOf('.onReady((context:')))
 assert.match(entry,/this\.state\.enterChat\(this\.session\)/)
 assert.match(page,/onRetry: \(\) => \{ this\.state\.openChat\(this\.session\) \}/)
})
