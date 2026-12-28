const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const {harness,message}=require('./state-harness.cjs')
function attempt(){const p=path.join(__dirname,'../src/main/ets/state/ForwardAttempt.ets');assert.ok(fs.existsSync(p),'forward progress must survive an individual target retry');const c={exports:{}};vm.runInNewContext(ts.transpileModule(fs.readFileSync(p,'utf8'),{compilerOptions:{module:1,target:9}}).outputText,c);return new c.exports.ForwardAttempt()}
async function setup(){const h=harness(),s=h.state.session('p2p:peer');await h.state.openChat(s);let serial=0
 h.sdk.messageCreator.createTextMessage=text=>message({text,isSelf:true,messageClientId:'new'+(++serial)})
 h.sdk.messageCreator.createForwardMessage=original=>message({text:original.text,isSelf:true,messageClientId:'new'+(++serial)})
 return {...h,s}}
test('a failed note retries only the note with the same SDK-created entity, never the successful body',async()=>{
 const h=await setup(),progress=attempt(),source=new h.MessageModel(message({messageClientId:'source'}));let fail=true;const calls=[]
 h.sdk.messageService.sendMessage=async(native,conversationId)=>{calls.push(native);if(native.text==='note'&&fail)throw Error('offline');return{message:{...native,conversationId,sendingState:1}}}
 assert.equal(await h.state.forwardMessages(h.s,[source],'p2p:peer','normal','note',progress),false)
 fail=false;assert.equal(await h.state.forwardMessages(h.s,[source],'p2p:peer','normal','note',progress),true)
 assert.deepEqual(calls.map(x=>x.text),['hello','note','note']);assert.equal(calls[1],calls[2]);assert.notEqual(calls[0],source.message)
})
test('partially completed normal forwards resume the unsent sources and a changed note does not repeat the body',async()=>{
 const h=await setup(),progress=attempt(),models=['first','second'].map((text,i)=>new h.MessageModel(message({text,messageClientId:'s'+i})));let fail=true;const calls=[]
 h.sdk.messageService.sendMessage=async(native,conversationId)=>{calls.push(native.text);if(native.text==='second'&&fail)throw Error('offline');return{message:{...native,conversationId,sendingState:1}}}
 assert.equal(await h.state.forwardMessages(h.s,models,'p2p:peer','normal','old note',progress),false)
 fail=false;assert.equal(await h.state.forwardMessages(h.s,models,'p2p:peer','normal','new note',progress),true)
 assert.deepEqual(calls,['first','second','second','new note'])
})
test('progress cannot leak into another source, target, login lifetime or mode',()=>{
 const p=attempt();p.bind('first','note');p.completedIds.add('a');p.merged=true;p.noteSent=true
 p.bind('first','edited');assert.equal(p.completedIds.has('a'),true);assert.equal(p.noteSent,false)
 p.bind('other','edited');assert.equal(p.completedIds.size,0);assert.equal(p.merged,false);assert.equal(p.prepared.size,0)
})

test('closing the picker while a send is pending stops later bodies and notes',async()=>{
 const h=await setup(),p=attempt(),models=['first','second'].map((text,i)=>new h.MessageModel(message({text,messageClientId:'s'+i})))
 let valid=true,release;p.permitted=()=>valid;const calls=[]
 h.sdk.messageService.sendMessage=(native,conversationId)=>{calls.push(native.text);return new Promise(resolve=>release=()=>resolve({message:{...native,conversationId,sendingState:1}}))}
 const sending=h.state.forwardMessages(h.s,models,'p2p:peer','normal','note',p)
 while(!release)await new Promise(r=>setImmediate(r));valid=false;release()
 assert.equal(await sending,false);assert.deepEqual(calls,['first'])
})
