const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict');
const ts=require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
const listeners=new Map(),pending=[];let user='one';
const service={on:(n,f)=>listeners.set(n,f),off:(n,f)=>{if(listeners.get(n)===f)listeners.delete(n)},getConversationList:()=>new Promise(resolve=>pending.push(resolve)),getUnreadCountByFilter:async()=>42};
const core={localConversation:true,sdk:{loginService:{getLoginUser:()=>user},localConversationService:service,conversationService:service}};
const enums={V2NIMConversationType:{V2NIM_CONVERSATION_TYPE_P2P:1,V2NIM_CONVERSATION_TYPE_TEAM:2,V2NIM_CONVERSATION_TYPE_SUPER_TEAM:3}};
const cache=new Map();
function load(file){file=path.resolve(file);if(cache.has(file))return cache.get(file);const c={exports:{},require:n=>n==='@nimsdk/base'?enums:n==='@nimkit-overseas/chat_core_os'?{ChatCore:core}:load(path.join(path.dirname(file),n+'.ets')),ObservedV2:x=>x,Trace:()=>{},Computed:()=>{},console};vm.runInNewContext(ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:1,target:7,experimentalDecorators:true}}).outputText,c);cache.set(file,c.exports);return c.exports;}
const {ConversationState}=load(path.join(__dirname,'../src/main/ets/state/ConversationState.ets'));
const tick=()=>new Promise(r=>setImmediate(r));const item=(id,order=1)=>({conversationId:id,sortOrder:order,unreadCount:1,type:1});
(async()=>{
 const s=new ConversationState();s.attach();pending.shift()({conversationList:[item('ghost'),item('a')],offset:0,finished:true});await tick();assert.equal(s.items.length,2);assert.equal(s.unreadCount,42);
 const previous=s.items[1];const updated=item('a',3);listeners.get('onConversationChanged')([updated]);assert.equal(s.items.find(x=>x.conversation.conversationId==='a'),previous);assert.equal(previous.conversation,updated);
 const refresh=s.refresh();listeners.get('onConversationChanged')([item('live',10)]);listeners.get('onConversationDeleted')(['a']);pending.shift()({conversationList:[item('a'),item('server',2)],offset:0,finished:true});await refresh;
 assert.deepEqual(Array.from(s.items,x=>x.conversation.conversationId),['live','server'],'refresh reconciles stale rows and retains live change/delete events');
 const late=s.refresh();s.detach();pending.shift()({conversationList:[item('late')],offset:0,finished:true});await late;assert.equal(s.items.length,0);assert.equal(listeners.size,0);
 user='two';s.attach();pending.shift()({conversationList:[item('new-account')],offset:0,finished:true});await tick();assert.equal(s.items[0].conversation.conversationId,'new-account');s.detach();
 core.localConversation=false;user='cloud';s.attach();pending.shift()({conversationList:[item('p2p'),{...item('team'),type:2,unreadCount:0,mute:true}],offset:0,finished:true});await tick();assert.equal(s.visible.length,2,'all conversations include muted, read, P2P and group conversations');s.detach();
 console.log('PASS: conversation refresh/event race, unread query, late response and account listener isolation');
})().catch(e=>{console.error(e);process.exitCode=1});
