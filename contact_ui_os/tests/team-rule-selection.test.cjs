const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),{EventEmitter}=require('node:events')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function fixture(){
 const file=path.join(__dirname,'../src/main/ets/view/TeamRuleSelection.ets');assert.ok(fs.existsSync(file),'missing UI rule selection coordinator')
 let account='self';const sdk={loginService:{getLoginUser:()=>account},teamService:new EventEmitter()}
 const context={exports:{},require:()=>({ChatCore:{sdk}})}
 const source=fs.readFileSync(file,'utf8').replaceAll('@ObservedV2','').replaceAll('@Trace ','')
 vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{target:9,module:1}}).outputText,context)
 const rule=new context.exports.TeamRuleSelection();rule.attach('g',0)
 return {rule,sdk,switchAccount:()=>account='other'}
}
test('selection moves immediately; late old cached team data cannot move the check back',async()=>{
 const {rule}=fixture();let resolve;const wait=new Promise(r=>resolve=r)
 const request=rule.choose('inviteMode',0,()=>wait)
 assert.equal(rule.value('inviteMode',1),0);assert.equal(rule.pending,'inviteMode')
 assert.equal(await rule.choose('inviteMode',1,async()=>true),false)
 resolve(true);assert.equal(await request,true);assert.equal(rule.value('inviteMode',1),0)
 rule.reconcile('inviteMode',0);assert.equal(rule.value('inviteMode',1),1)
})
test('a failed update rolls back only its display target and always releases the pending guard',async()=>{
 const {rule}=fixture();assert.equal(await rule.choose('updateInfoMode',0,async()=>false),false)
 assert.equal(rule.value('updateInfoMode',1),1);assert.equal(rule.pending,'')
 assert.equal(await rule.choose('mute',1,async()=>{throw Error('offline')}),false)
 assert.equal(rule.value('mute',0),0);assert.equal(rule.pending,'')
})
test('real native notifications reconcile confirmations and later remote changes, without touching SDK objects',async()=>{
 const {rule,sdk}=fixture();await rule.choose('inviteMode',0,async()=>true)
 const native={teamId:'g',teamType:0,inviteMode:1};sdk.teamService.emit('onTeamInfoUpdated',native)
 assert.equal(rule.value('inviteMode',native.inviteMode),1);assert.deepEqual(native,{teamId:'g',teamType:0,inviteMode:1})
})
test('hidden or changed-account requests cannot restore stale selection; detach removes native listeners',async()=>{
 for(const hidden of [false,true]){const h=fixture();let resolve;const wait=new Promise(r=>resolve=r),request=h.rule.choose('inviteMode',0,()=>wait)
 if(hidden)h.rule.detach();else h.switchAccount();resolve(true);assert.equal(await request,false)
 h.rule.detach();assert.equal(h.rule.pending,'');assert.equal(h.sdk.teamService.listenerCount('onTeamInfoUpdated'),0)}
})

test('an old page request cannot detach the newly attached group selection',async()=>{
 const {rule,sdk}=fixture();let resolve
 const request=rule.choose('inviteMode',0,()=>new Promise(r=>resolve=r))
 rule.attach('other',0);await rule.choose('updateInfoMode',0,async()=>true)
 resolve(true);assert.equal(await request,false)
 assert.equal(rule.value('updateInfoMode',1),0)
 assert.equal(sdk.teamService.listenerCount('onTeamInfoUpdated'),1)
 rule.detach()
})
