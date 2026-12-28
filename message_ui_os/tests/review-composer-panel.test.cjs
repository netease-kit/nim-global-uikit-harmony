const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const src=fs.readFileSync(path.join(__dirname,'../src/main/ets/view/ComposerPanels.ets'),'utf8'),a=src.indexOf('  private async chooseAttachment('),b=src.indexOf('  @Builder',a)
const c={exports:{},ComposerPanel:{Attachments:2,None:0}};vm.runInNewContext(ts.transpileModule('class Panel{'+src.slice(a,b)+'};exports.Panel=Panel',{compilerOptions:{target:9,module:1}}).outputText,c)
test('choosing an attachment closes More immediately and completion never restores or overwrites panel state',async()=>{
 for(const state of ['complete','cancel','hidden','account','user-more','user-keyboard']){
  let resolve;const pending=new Promise(r=>resolve=r),p=new c.exports.Panel(),session={inputAllowed:true,panel:2,actionFailed:false}
  Object.assign(p,{active:true,picking:false,generation:0,session,state:{accountId:'self',chooseMedia:()=>pending,chooseFile:()=>pending},onPanelChange:panel=>{session.panel=panel}})
  const request=p.chooseAttachment(false);assert.equal(p.picking,true);assert.equal(session.panel,0,'More closes as soon as the picker starts')
  if(state==='hidden'){p.active=false;p.generation++}else if(state==='account')p.state.accountId='other'
  else if(state==='user-more')session.panel=2
  else if(state==='user-keyboard')session.panel=0
  resolve();await request;assert.equal(p.picking,state==='hidden')
  assert.equal(session.panel,state==='user-more'?2:0,'async completion must not reopen More or replace later user state')
 }
})
test('attachment panel uses the shared panel callback and never writes panel state after picking',()=>{
 const method=src.slice(a,b)
 assert.match(method,/this\.onPanelChange\(ComposerPanel\.None\)/)
 assert.doesNotMatch(method,/session\.panel\s*=/)
 const composer=fs.readFileSync(path.join(__dirname,'../src/main/ets/view/ChatComposer.ets'),'utf8')
 assert.match(composer,/ComposerPanels\(\{ session: this\.session, onEmoji:[\s\S]*?onPanelChange: \(panel: ComposerPanel\) => this\.onPanelChange\(panel\)/)
})
