const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function load(file,imports){const context={exports:{},require:()=>imports};vm.runInNewContext(ts.transpileModule(fs.readFileSync(file,'utf8').replace(/@(?:ObservedV2|Trace|Computed)\s*/g,''),{compilerOptions:{target:9,module:1}}).outputText,context);return context.exports}
test('the same mounted permission rows read pending selection immediately before the SDK promise finishes',async()=>{
 const view=path.join(__dirname,'../src/main/ets/view/TeamRuleChoice.ets');assert.ok(fs.existsSync(view),'permission rows must own reactive selection rather than a captured Builder boolean')
 const sdk={loginService:{getLoginUser:()=> 'self'},teamService:{on(){},off(){}}}
 const {TeamRuleSelection}=load(path.join(__dirname,'../src/main/ets/view/TeamRuleSelection.ets'),{ChatCore:{sdk}})
 const source=fs.readFileSync(view,'utf8').slice(0,fs.readFileSync(view,'utf8').indexOf('  build()'))+'\n}'
 const compiled=source.replace('@ComponentV2','').replace('export struct','export class').replace(/@(?:Local|Param|Require|Computed|Event)\s*/g,'')
 const native={inviteMode:0,updateInfoMode:0};const state={team:()=>native,busy:false}
 const c={exports:{},require:()=>({ContactState:{shared:state},OsUiState:{shared:{}},TeamRuleSelection}),$r:key=>key}
 vm.runInNewContext(ts.transpileModule(compiled,{compilerOptions:{target:9,module:1}}).outputText,c)
 for(const field of ['inviteMode','updateInfoMode']){
  const rules=new TeamRuleSelection();rules.attach('g',0)
  const owner=new c.exports.TeamRuleChoice(),all=new c.exports.TeamRuleChoice();let resolve
  Object.assign(owner,{teamId:'g',field,target:0,rules});Object.assign(all,{teamId:'g',field,target:1,rules})
  assert.equal(owner.checked,true);assert.equal(all.checked,false)
  let request;all.onSelect=()=>{request=rules.choose(field,1,()=>new Promise(r=>resolve=r))};all.select()
  assert.equal(all.checked,true);assert.equal(owner.checked,false,'the old check disappears in the still-mounted row')
  assert.equal(native[field],0,'no SDK object was rewritten for the preview')
  resolve(false);await request;assert.equal(all.checked,false);assert.equal(owner.checked,true,'failed writes restore the old check')
  rules.detach()
 }
})

test('mute and invitee consent read pending targets in-place and roll back a failed SDK write',async()=>{
 const sdk={loginService:{getLoginUser:()=> 'self'},teamService:{on(){},off(){}}}
 const {TeamRuleSelection}=load(path.join(__dirname,'../src/main/ets/view/TeamRuleSelection.ets'),{ChatCore:{sdk}})
 const file=path.join(__dirname,'../src/main/ets/view/TeamRuleSwitch.ets'),source=fs.readFileSync(file,'utf8').split('  build()')[0]+'\n}'
 const native={chatBannedMode:0,agreeMode:0},state={team:()=>native,busy:false},c={exports:{},require:()=>({ContactState:{shared:state},V2NIMTeamChatBannedMode:{V2NIM_TEAM_CHAT_BANNED_MODE_UNBAN:0},V2NIMTeamAgreeMode:{V2NIM_TEAM_AGREE_MODE_AUTH:0}})}
 vm.runInNewContext(ts.transpileModule(source.replace('@ComponentV2','').replace('export struct','export class').replace(/@(?:Param|Local|Require|Computed|Event)\s*/g,''),{compilerOptions:{target:9,module:1}}).outputText,c)
 for(const [field,value,previous] of [['chatBannedMode',1,false],['agreeMode',1,true]]){
  const rules=new TeamRuleSelection();rules.attach('g',0);const view=new c.exports.TeamRuleSwitch();Object.assign(view,{teamId:'g',field,rules})
  assert.equal(view.checked,previous);let release
  const request=rules.choose(field,value,()=>new Promise(r=>release=r));assert.equal(view.checked,!previous)
  assert.equal(native[field],0,'SDK entity is not overwritten optimistically');release(false);await request;assert.equal(view.checked,previous);rules.detach()
 }
})
