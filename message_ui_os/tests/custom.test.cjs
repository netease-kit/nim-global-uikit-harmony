const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict');
const ts=require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
const sdk={messageConverter:{messageSerialization:x=>JSON.stringify(x),messageDeserialization:x=>JSON.parse(x)}};
const base={IM_ELITE_SDK_VERSION_HUMAN:'test',V2NIMMessageType:{V2NIM_MESSAGE_TYPE_CUSTOM:100},V2NIMMessageSendingState:{V2NIM_MESSAGE_SENDING_STATE_SUCCEEDED:1}};
const cache=new Map();function load(file){file=path.resolve(file);if(cache.has(file))return cache.get(file);const c={exports:{},require:n=>n==='@nimsdk/base'?base:n.includes('chat_core')?{ChatCore:{sdk}}:load(path.join(path.dirname(file),n+'.ets'))};vm.runInNewContext(ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:1,target:7}}).outputText,c);cache.set(file,c.exports);return c.exports}
const dir=path.join(__dirname,'../src/main/ets/custom');const payload=load(path.join(dir,'CustomPayload.ets'));
assert.equal(payload.parseMerge(JSON.stringify({type:101,data:{url:'https://x',md5:'a'.repeat(32),depth:1,sessionName:'chat'}})).sessionName,'chat');
assert.equal(payload.parseMerge(JSON.stringify({type:101,url:'https://x'})),undefined);assert.equal(payload.parseMerge('{'),undefined);
assert.equal(payload.parseMultiLine(JSON.stringify({type:102,data:{title:'Title',body:'Body'}})).body,'Body');assert.equal(payload.parseMultiLine(JSON.stringify({type:102,data:{title:1,body:'Body'}})),undefined);
const {MergeProtocol}=load(path.join(dir,'MergeProtocol.ets'));
const message=(id,time,type=0)=>({messageClientId:id,conversationId:'c',senderId:'a',createTime:time,sendingState:1,messageType:type,serverExtension:JSON.stringify({yxAitMsg:{a:'a'},yxReplyMsg:{id:'x'},keep:1}),threadReply:{x:1},text:'hello'});
const a=message('a',2),b=message('b',1,2),foreign=message('foreign',0);foreign.conversationId='other';const failed=message('failed',0);failed.sendingState=2;
const encoded=MergeProtocol.encode([a,b,foreign,failed],new Map([['a',{accountId:'a',name:'Alice',avatar:'url'}]]),m=>m.text||'type');const lines=encoded.content.split('\n');
assert.equal(JSON.parse(lines[0]).terminal,3);assert.equal(JSON.parse(lines[0]).message_count,2);assert.equal(JSON.parse(lines[1]).messageClientId,'b');assert.equal(encoded.depth,1);assert.equal(encoded.abstracts.length,2);
const native=JSON.parse(lines[1]);assert.equal(native.threadReply,undefined);const ext=JSON.parse(native.serverExtension);assert.equal(ext.yxAitMsg,undefined);assert.equal(ext.yxReplyMsg,undefined);assert.equal(ext.keep,1);assert.equal(ext.mergedMessageNickKey,'Alice');assert.ok(a.threadReply);assert.ok(JSON.parse(a.serverExtension).yxAitMsg);
assert.equal(MergeProtocol.decode(encoded.content).length,2);assert.throws(()=>MergeProtocol.decode(lines[0]+'\n'),/count|empty/i);
const deep=message('deep',0,100);deep.attachment={raw:JSON.stringify({type:101,data:{depth:3,url:'https://x',md5:'a'.repeat(32)}})};assert.throws(()=>MergeProtocol.encode([deep],new Map(),()=>''),/eligible/i);assert.throws(()=>MergeProtocol.encode(Array.from({length:101},()=>a),new Map(),()=>''),/100/);
console.log('PASS: 101 wrapper/header/body, SDK converter roundtrip, ordering/filtering/depth, original immutability, 102 validation');
