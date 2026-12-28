import test from 'node:test';
import assert from 'node:assert/strict';
import { RequestEpoch, applyCommentChange, mergeCommentQuery, mentionExtension } from '../src/main/ets/logic/MessageSdkRules.ts';
test('closed/reopened or signed out chat rejects stale request completion',()=>{
 const epoch=new RequestEpoch();const first=epoch.begin('chat');epoch.invalidate('chat');
 assert.equal(epoch.current('chat',first),false);
 const second=epoch.begin('chat');assert.equal(epoch.current('chat',second),true);
 epoch.clear();assert.equal(epoch.current('chat',second),false);
 const third=epoch.begin('chat');assert.notEqual(third,first);assert.notEqual(third,second);assert.equal(epoch.current('chat',first),false);
});
test('comment remove during pending query cannot be resurrected by the query snapshot',()=>{
 const initial=[{operatorId:'me',index:3}];const removal={operatorId:'me',index:3,add:false};
 assert.deepEqual(mergeCommentQuery(initial,[removal]),[]);
 assert.deepEqual(applyCommentChange(initial,{operatorId:'me',index:3,add:true,comment:initial[0]}),initial);
});
test('mention protocol groups duplicate targets and uses old inclusive end offsets',()=>{
 const value=mentionExtension([{start:0,end:5,accountId:'amy',text:'@Amy ',all:false},
 {start:9,end:14,accountId:'amy',text:'@Amy ',all:false}]);
 assert.equal(value.yxAitMsg.amy.segments.length,2);
 assert.equal(value.yxAitMsg.amy.segments[0].end,4);
 assert.equal(value.yxAitMsg.amy.accountId,'amy');
 assert.equal(mentionExtension([{start:0,end:5,accountId:'',text:'@All ',all:true}]).yxAitMsg.ait_all.accountId,'ait_all');
});
test('push jump points P2P receiver to sender and preserves team identity',async()=>{
 const { buildMessagePushPayload }=await import('../src/main/ets/logic/MessagePushPayload.ts');
 const p2p=buildMessagePushPayload(false,'sender','recipient');
 assert.deepEqual(p2p.harmonyField.payload.notification.clickAction.data,{sessionType:'p2p',sessionId:'sender'});
 const group=buildMessagePushPayload(true,'sender','team-1');
 assert.deepEqual(group.harmonyField.payload.notification.clickAction.data,{sessionType:'team',sessionId:'team-1'});
});
