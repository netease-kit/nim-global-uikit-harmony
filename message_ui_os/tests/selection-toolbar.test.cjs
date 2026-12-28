const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const {harness,message}=require('./state-harness.cjs')
function toolbar(){
 const file=path.join(__dirname,'../src/main/ets/view/MessageSelectionToolbar.ets');assert.ok(fs.existsSync(file),'toolbar must observe the live session instead of a captured enabled boolean')
 const policy={exports:{}};vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/logic/MessagePolicy.ts'),'utf8'),{compilerOptions:{module:1,target:9}}).outputText,policy)
 const source=fs.readFileSync(file,'utf8').split('  build()')[0]+'\n}'
 const c={exports:{},...policy.exports,require:()=>({...policy.exports,MessageState:{shared:{}},OsUiState:{shared:{}},ForwardMode:{Merge:'merge',Normal:'normal'}})}
 vm.runInNewContext(ts.transpileModule(source.replace('@ComponentV2','').replace('export struct','export class').replace(/@(?:Param|Local|Require|Computed|Event)\s*/g,''),{compilerOptions:{module:1,target:9}}).outputText,c)
 return new c.exports.MessageSelectionToolbar()
}
test('the same mounted toolbar disables every action at zero, recovers on selection and respects SDK limits',()=>{
 const {state,MessageModel}=harness(),s=state.session('p2p:peer'),bar=toolbar()
 s.messages=Array.from({length:101},(_,i)=>new MessageModel(message({messageClientId:'m'+i})))
 s.inputAllowed=true;bar.session=s;bar.sdkReady=true
 const select=n=>s.selectedIds=s.messages.slice(0,n).map(m=>m.message.messageClientId)
 select(1);assert.equal(bar.forwardEnabled,true);assert.equal(bar.mergeEnabled,true);assert.equal(bar.deleteEnabled,true)
 select(0);assert.equal(bar.forwardEnabled,false);assert.equal(bar.mergeEnabled,false);assert.equal(bar.deleteEnabled,false)
 select(11);assert.equal(bar.forwardEnabled,false);assert.equal(bar.mergeEnabled,true)
 select(101);assert.equal(bar.mergeEnabled,false)
 select(1);s.inputAllowed=false;assert.equal(bar.forwardEnabled,false);assert.equal(bar.mergeEnabled,false);assert.equal(bar.deleteEnabled,true)
 bar.sdkReady=false;assert.equal(bar.deleteEnabled,false)
})

test('domestic batch rules keep failed messages deletable, disable in-flight AI selection and disallow antispam forwarding',()=>{
 const {state,MessageModel}=harness(),s=state.session('p2p:peer'),bar=toolbar();s.inputAllowed=true;bar.session=s;bar.sdkReady=true
 const select=native=>{const model=new MessageModel(message(native));s.messages=[model];s.selectedIds=[model.message.messageClientId];return model}
 const blocked=select({localExtension:JSON.stringify({isServerAntispam:true})})
 assert.equal(bar.forwardEnabled,false);assert.equal(bar.mergeEnabled,false);assert.equal(bar.deleteEnabled,true)
 const failed=select({sendingState:2});assert.equal(failed.selectable,true);assert.equal(bar.forwardEnabled,false);assert.equal(bar.mergeEnabled,false)
 const streaming=select({aiConfig:{aiStatus:2,aiStreamStatus:-1}});assert.equal(streaming.selectable,false)
 s.selectedIds=[];s.toggleSelected(streaming);assert.equal(s.selectedIds.length,0)
 const done=select({aiConfig:{aiStatus:2,aiStreamStatus:4}});assert.equal(done.selectable,true)
})
