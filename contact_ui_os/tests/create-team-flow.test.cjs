const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { deferred } = require('./state-harness.cjs')
function harness() {
 const file=path.join(__dirname,'../src/main/ets/pages/CreateTeamPage.ets')
 assert.ok(fs.existsSync(file),'creation needs an independent members-first page')
 const source=fs.readFileSync(file,'utf8');const calls=[];let account='self';const pending=deferred()
 const state={busy:false,currentAccountId:'self',name:id=>({self:'Me',a:'Alice',b:'Bob'}[id]??id),user:id=>({name:({self:'Me',a:'Alice',b:'Bob'}[id]??id)}),onCreateTeam:async(p,ids)=>{calls.push(['create',p,ids]);return pending.promise}}
 const core={sdk:{loginService:{getLoginUser:()=>account}}}
 const context={exports:{},Curve:{EaseOut:0},ChatCore:core,teamCreationParams:(name,intro,avatar,discussion,names)=>({name:name.trim()||names.join('、'),intro,avatar,discussion}),randomTeamAvatar:()=> 'preset',
 teamConversationId:(id,type)=>`team:${id}`,RouteNames:{CHAT:'Chat'},ChatRouteParams:class{constructor(id){this.conversationId=id}},openProfileChat:(_stack,id)=>calls.push(['existing',id])}
 const start=source.indexOf('  private toggle('),end=source.indexOf('  @Builder',start);assert.ok(start>=0&&end>start)
 const fields=`activePage=true;selected=[];groupName='';groupAvatar='';defaultAvatar='preset';step='members';selectedMode=false;submitting=false;discussion=false;state;pathStack;
 getUIContext(){return {getFocusController:()=>({clearFocus:()=>{}}),animateTo:(_o,change)=>change()}};ui={direction:0};`
 vm.runInNewContext(ts.transpileModule(`export class Page{${fields}${source.slice(start,end)}}`,{compilerOptions:{module:1,target:9}}).outputText,context)
 const page=new context.exports.Page();page.state=state;page.pathStack={getAllPathName:()=>['Create'],replacePathByName:(...a)=>calls.push(['replace',...a]),pop:(...a)=>calls.push(['pop',...a])}
 return {page,state,calls,pending,setAccount:v=>account=v}
}
test('selection comes first, blocks empty continuation, and returning retains the chosen people and optional fields',()=>{
 const {page:p}=harness();p.continueCreation();assert.equal(p.step,'members');p.toggle('a');p.continueCreation();assert.equal(p.step,'details');p.groupName='Draft';p.groupAvatar='chosen';p.back();assert.equal(p.step,'members');assert.deepEqual(Array.from(p.selected),['a']);assert.equal(p.groupName,'Draft');p.toggle('a');assert.equal(p.selected.length,0)
})
test('selected-only view returns to the picker without losing the selection',()=>{const {page:p}=harness();p.toggle('a');p.selectedMode=true;p.back();assert.equal(p.selectedMode,false);assert.deepEqual(Array.from(p.selected),['a'])})
test('blank optional fields create with the preset and member fallback, one request while pending, and replace the form with chat',async()=>{
 const h=harness(),p=h.page;p.toggle('a');p.continueCreation();const task=p.save();await p.save();assert.equal(h.calls.length,1);assert.equal(h.calls[0][1].name,'Me、Alice');assert.equal(h.calls[0][1].avatar,'preset');assert.deepEqual(Array.from(h.calls[0][2]),['a']);h.pending.resolve({teamId:'created',teamType:1});await task;assert.equal(h.calls[1][0],'replace');assert.equal(h.calls[1][1],'Chat');assert.equal(h.calls[1][2].conversationId,'team:created')
})
test('network failure retains selected members and optional fields for retry',async()=>{const h=harness(),p=h.page;p.toggle('b');p.continueCreation();p.groupName='Custom';p.groupAvatar='image';const task=p.save();h.pending.resolve(undefined);await task;assert.equal(p.submitting,false);assert.equal(p.step,'details');assert.equal(p.groupName,'Custom');assert.equal(p.groupAvatar,'image');assert.deepEqual(Array.from(p.selected),['b']);assert.equal(h.calls.length,1)})
test('a hidden or different-account creation response cannot navigate',async()=>{for(const change of [h=>h.page.activePage=false,h=>h.setAccount('other')]){const h=harness(),p=h.page;p.toggle('a');p.continueCreation();const task=p.save();change(h);h.pending.resolve({teamId:'late',teamType:1});await task;assert.equal(h.calls.length,1)}})
test('returning from an existing chat reuses the one-chat stack after creation',async()=>{const h=harness(),p=h.page;p.pathStack.getAllPathName=()=>['Chat','Create'];p.toggle('a');p.continueCreation();const task=p.save();h.pending.resolve({teamId:'new',teamType:1});await task;assert.equal(h.calls[1][0],'pop');assert.equal(h.calls[2][0],'existing');assert.equal(h.calls[2][1],'team:new')})
