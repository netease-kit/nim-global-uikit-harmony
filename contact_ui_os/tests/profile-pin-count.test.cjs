const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),{EventEmitter}=require('node:events')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function fixture(){
 let account='self',resolve
 const sdk={loginService:{getLoginUser:()=>account},messageService:new EventEmitter()}
 sdk.messageService.getPinnedMessageList=()=>new Promise(r=>resolve=r)
 const c={exports:{},require:id=>id.includes('chat_core')?{ChatCore:{sdk}}:{V2NIMMessagePinState:{V2NIM_MESSAGE_PIN_STATE_NOT_PINNED:0}}}
 let src=fs.readFileSync(path.join(__dirname,'../src/main/ets/view/ProfilePinCount.ets'),'utf8').replaceAll('@ObservedV2','').replaceAll('@Trace ','')
 vm.runInNewContext(ts.transpileModule(src,{compilerOptions:{target:9,module:1}}).outputText,c)
 return {counter:new c.exports.ProfilePinCount(),sdk,resolve:pins=>resolve(pins),switchAccount:()=>account='other'}
}
const pin=id=>({messageRefer:{conversationId:'c',messageClientId:id}})
const tick=()=>new Promise(r=>setImmediate(r))
test('real pin count is unknown until SDK returns; native notifications during load win over stale local results',async()=>{
 const h=fixture();h.counter.show('c');assert.equal(h.counter.count,undefined)
 h.sdk.messageService.emit('onMessagePinNotification',{pin:pin('new'),pinState:1})
 h.sdk.messageService.emit('onMessagePinNotification',{pin:pin('old'),pinState:0})
 h.resolve([pin('old')]);await tick();assert.equal(h.counter.count,1)
 h.sdk.messageService.emit('onMessagePinNotification',{pin:pin('new'),pinState:0});assert.equal(h.counter.count,0)
})
test('hidden/changed-account results cannot update the profile or keep SDK listeners attached',async()=>{
 for(const hidden of [false,true]){const h=fixture();h.counter.show('c');if(hidden)h.counter.hide();else h.switchAccount();h.resolve([pin('late')]);await tick();assert.equal(h.counter.count,undefined);h.counter.hide();assert.equal(h.sdk.messageService.listenerCount('onMessagePinNotification'),0)}
})
