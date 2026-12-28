const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),{EventEmitter}=require('node:events')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function fixture(){
 const store=new Map(),active={conversationId:''},sdk={loginService:{getLoginUser:()=> 'self'},messageService:new EventEmitter(),localConversationService:new EventEmitter(),conversationService:new EventEmitter()}
 const core={ChatCore:{sdk,appKey:'app',localConversation:true},OsActiveChat:{shared:active}},prefs={getPreferencesSync:()=>({getSync:(k,d)=>store.get(k)??d,putSync:(k,v)=>store.set(k,v),flush:async()=>{}})}
 const load=(file,require)=>{const c={exports:{},require};vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets',file),'utf8').replaceAll('@ObservedV2','').replaceAll('@Trace ',''),{compilerOptions:{target:9,module:1}}).outputText,c);return c.exports}
 const logic=load('model/MentionLedger.ts',()=>({}))
 const {ConversationMentions}=load('state/ConversationMentions.ets',id=>id.includes('ArkData')?{preferences:prefs}:id.includes('chat_core')?core:id.includes('MentionLedger')?logic:{})
 const tracker=new ConversationMentions();tracker.attach({});return {tracker,sdk,active,store,logic}
}
const mention=(id='m',conversationId='g',to='self')=>({messageClientId:id,conversationId,conversationType:2,isSelf:false,serverExtension:JSON.stringify({yxAitMsg:{[to]:{text:'@Self',segments:[{start:0,end:4}]}}})})
test('native receive tracks own/all group mentions once; self, plain @, P2P, active chat are excluded',()=>{
 const {tracker,sdk,active}=fixture(),receive=x=>sdk.messageService.emit('onReceiveMessages',x)
 receive([mention(),mention(),mention('other','other','peer'),{...mention('p','p'),conversationType:1},{...mention('own','own'),isSelf:true},{...mention('plain','plain'),serverExtension:undefined}])
 assert.deepEqual(Array.from(tracker.ids),['g'])
 active.conversationId='active';receive([mention('now','active'),mention('all','all','ait_all')])
 assert.deepEqual(Array.from(tracker.ids),['g','all'])
})
test('revoke keeps other mentions; unread zero/entering/deleting clear and persist; detach removes native listeners',()=>{
 const {tracker,sdk,store}=fixture();sdk.messageService.emit('onReceiveMessages',[mention('1'),mention('2')])
 sdk.messageService.emit('onMessageRevokeNotifications',[{messageRefer:{messageClientId:'1',conversationId:'g'}}]);assert.deepEqual(Array.from(tracker.ids),['g'])
 sdk.localConversationService.emit('onConversationChanged',[{conversationId:'g',unreadCount:0}]);assert.equal(tracker.ids.length,0)
 sdk.messageService.emit('onReceiveMessages',[mention()]);tracker.clear('g');assert.equal(tracker.ids.length,0)
 sdk.messageService.emit('onReceiveMessages',[mention()]);sdk.localConversationService.emit('onConversationDeleted',['g']);assert.equal(tracker.ids.length,0)
 assert.ok([...store.values()].includes('{}'))
 tracker.detach();assert.equal(sdk.messageService.listenerCount('onReceiveMessages'),0);assert.equal(sdk.localConversationService.listenerCount('onConversationChanged'),0)
})
test('restart restores IDs; switching account isolates history and rejects stale-account events',()=>{
 const {tracker,sdk}=fixture();sdk.messageService.emit('onReceiveMessages',[mention()]);tracker.detach();tracker.attach({});assert.deepEqual(Array.from(tracker.ids),['g'])
 sdk.loginService.getLoginUser=()=> 'other';sdk.messageService.emit('onReceiveMessages',[mention('late','late','other')]);assert.deepEqual(Array.from(tracker.ids),['g'])
 tracker.attach({});assert.equal(tracker.ids.length,0)
})
test('protocol parser rejects malformed envelopes and does not interpret text as a mention',()=>{
 const {logic}=fixture();for(const ext of [undefined,'@self','null','[]','{"yxAitMsg":[]}','{}'])assert.equal(logic.mentionsAccount(ext,'self'),false)
 assert.equal(logic.mentionsAccount(mention().serverExtension,'self'),true)
})
