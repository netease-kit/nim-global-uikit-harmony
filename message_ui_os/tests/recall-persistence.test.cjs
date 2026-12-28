const test=require('node:test'),assert=require('node:assert/strict')
const {harness,message}=require('./state-harness.cjs')
const flush=()=>new Promise(r=>setImmediate(r))
function fixture(){
 const h=harness(),original=message({messageClientId:'original',senderId:'me',isSelf:true,createTime:Date.now()-1000,text:'edit after restart'})
 let records=[original],serial=0,fail=false
 h.state.context={resourceManager:{getStringSync:()=> 'Recalled'}}
 h.sdk.messageCreator.createTextMessage=text=>message({messageClientId:'local'+(++serial),text,isSelf:true,senderId:'me'})
 h.sdk.messageService.getMessageListEx=async()=>({messages:records,hasMore:false})
 h.sdk.messageService.updateMessageLocalExtension=async()=>{throw Error('original deleted by native SDK')}
 h.sdk.messageService.insertMessageToLocal=async(native,conversationId,senderId,createTime)=>{
  if(fail)throw Error('disk failure')
  const saved={...native,conversationId,senderId,createTime,isSelf:senderId==='me',sendingState:1}
  records.push(saved);h.calls.push(['insert-local',saved]);h.sdk.messageService.emit('onSendMessage',saved);return saved
 }
 h.sdk.messageService.revokeMessage=async()=>{records=records.filter(m=>m!==original);h.sdk.messageService.emit('onMessageRevokeNotifications',[{messageRefer:original,revokeAccountId:'me'}])}
 return {...h,original,records:()=>records,fail:value=>fail=value}
}
test('own recall stores exactly one local notice and reload keeps the re-edit text',async()=>{
 const h=fixture(),s=h.state.session('p2p:peer');await h.state.openChat(s)
 assert.equal(await h.state.recallMessage(s,s.messages[0]),true);await flush()
 assert.equal(h.calls.filter(c=>c[0]==='insert-local').length,1);assert.equal(s.messages.length,1);assert.equal(s.messages[0].recalled,true)
 assert.equal(h.calls.filter(c=>c[0]==='send').length,0)
 h.state.detachSdk();h.state.attachSdk();const next=h.state.session('p2p:peer');await h.state.openChat(next)
 assert.equal(next.messages.length,1);assert.equal(next.messages[0].recalled,true);assert.equal(next.messages[0].originalText,'edit after restart')
})
test('an unloaded peer recall persists locally, never stores peer content for editing, and invalidates existing quotes',async()=>{
 const h=fixture(),s=h.state.session('p2p:peer'),peer=message({messageClientId:'peer-original'}),quote=new h.MessageModel(message({messageClientId:'quote'}))
 quote.reply=new h.MessageModel(peer);s.messages=[quote];s.reply=quote.reply
 h.sdk.messageService.emit('onMessageRevokeNotifications',[{messageRefer:peer,revokeAccountId:'peer'}]);await flush()
 const saved=h.records().find(m=>m.localExtension);assert.ok(saved)
 const extension=JSON.parse(saved.localExtension);assert.equal(extension.revoke_message_client_id,'peer-original');assert.equal(extension.originalText,'')
 assert.equal(saved.isSelf,false);assert.equal(quote.replyMissing,true);assert.equal(quote.reply,undefined);assert.equal(s.reply,undefined)
})
test('a failed local insert is reported and a repeated native recall can retry the insert',async()=>{
 const h=fixture(),s=h.state.session('p2p:peer');await h.state.openChat(s);h.fail(true)
 assert.equal(await h.state.recallMessage(s,s.messages[0]),false);assert.equal(s.actionFailed,true)
 h.fail(false);h.sdk.messageService.emit('onMessageRevokeNotifications',[{messageRefer:h.original,revokeAccountId:'me'}]);await flush()
 assert.equal(h.calls.filter(c=>c[0]==='insert-local').length,1)
})

test('merged and saved snapshots remain independent when a live source is updated or recalled',()=>{
 const h=fixture(),s=h.state.session('p2p:peer'),native=message({messageClientId:'snapshot-source',text:'Live new text'}),live=new h.MessageModel(native)
 s.messages=[live]
 const snapshot=Object.freeze(message({messageClientId:'snapshot-source',text:'Saved old text'}))
 let wrapped=h.state.wrap([snapshot],true)
 assert.equal(wrapped[0].message,snapshot);assert.notEqual(wrapped[0],live);assert.equal(live.message,native)
 h.state.recalledSources.add(h.state.recallKey(snapshot))
 wrapped=h.state.wrap([snapshot],true);assert.equal(wrapped.length,1);assert.equal(wrapped[0].recalled,false)
 assert.equal(h.state.wrap([snapshot]).length,0,'late live history cannot resurrect a revoked source')
})

test('a reply lookup already in flight cannot restore a revoked quote from an old response',async()=>{
 const h=fixture(),s=h.state.session('p2p:peer'),root=message({messageClientId:'root'}),child=new h.MessageModel(message({messageClientId:'child',threadReply:root}))
 s.messages=[child];let release
 h.sdk.messageService.getMessageListByRefers=()=>new Promise(resolve=>release=resolve)
 const loading=h.state.hydrateReplies([child]);while(!release)await flush()
 h.sdk.messageService.emit('onMessageRevokeNotifications',[{messageRefer:root,revokeAccountId:'peer'}])
 release([root]);await loading;await flush()
 assert.equal(child.reply,undefined);assert.equal(child.replyMissing,true)
})
