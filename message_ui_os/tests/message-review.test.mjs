import test from 'node:test';
import assert from 'node:assert/strict';
import * as policy from '../src/main/ets/logic/MessagePolicy.ts';
import * as behavior from '../src/main/ets/logic/MessageBehavior.ts';
import * as mentions from '../src/main/ets/logic/MentionRanges.ts';
test('menus require success and CALL cannot reply, recall or save; sending cannot select',()=>{
 assert.equal(policy.canReply(0,false,1),true); assert.equal(policy.canReply(0,false,3),false);
 assert.equal(policy.canReply(12,false,1),false); assert.equal(policy.canSave(12,false,1),false);
 assert.equal(policy.canSave(0,false,2),false); assert.equal(policy.canSelect(false,3),false);
 assert.equal(policy.canRecall(true,false,false,100,200,300,12),false);
 assert.equal(policy.canRecall(true,false,false,100,400,300,0),false);
 assert.equal(policy.canCopy(100,false,102),true);
});
test('lookup in search/media cache cannot bypass loading the main timeline',()=>{
 assert.equal(behavior.timelineContains(['one'],'two'),false);
 assert.equal(behavior.timelineContains(['one'],'one'),true);
 assert.equal(behavior.matchingChatIndex(['OsChat','OsSharedMedia'],['other','wanted'],'wanted'),-1);
 assert.equal(behavior.matchingChatIndex(['OsChat','OsChat'],['other','wanted'],'wanted'),1);
});
test('media selection never falls back to unrelated first item',()=>{
 assert.equal(behavior.selectedMediaIndex(['one'],'missing'),-1);
 assert.equal(behavior.selectedMediaIndex(['one','nested'],'nested'),1);
});
test('time uses five-minute strict boundary and local calendar cross-day boundary',()=>{
 const a = new Date(2026,11,1,12,0).getTime();
 assert.equal(behavior.showMessageTime(a+300000,a),false);
 assert.equal(behavior.showMessageTime(a+300001,a),true);
 assert.equal(behavior.showMessageTime(new Date(2026,11,2,0,1).getTime(),new Date(2026,11,1,23,59).getTime()),true);
 assert.equal(behavior.formatMessageTimestamp(a,a),'12:00');
 assert.equal(behavior.formatMessageTimestamp(new Date(2025,0,2,3,4).getTime(),a),'2025-1-2 03:04');
 assert.equal(behavior.formatCallDuration(3661),'01:01:01');
 assert.equal(behavior.formatMessageTimestamp(new Date(2026,0,2,3,4).getTime(),a),'1-2 03:04');
 assert.equal(behavior.formatMessageTimestamp(new Date(2026,11,1,23,4).getTime(),a),'23:04');
});
test('editing mentions shifts untouched ranges and removes edited names',()=>{
 const range = new mentions.MentionRange(0,5,'alice','@Amy ');
 const shifted=mentions.reconcileMentions('@Amy hi','Hi @Amy hi',[range]);
 assert.equal(shifted[0].start,3); assert.equal(shifted[0].accountId,'alice');
 assert.deepEqual(mentions.reconcileMentions('@Amy hi','@A hi',[range]),[]);
 assert.deepEqual(mentions.reconcileMentions('@Amy hi','',[range]),[]);
 assert.equal(mentions.canMentionAll(false,'manager',0),false);
 assert.equal(mentions.canMentionAll(false,'manager',2),true);
 assert.equal(mentions.canMentionAll(true,'manager',0),true);
});
