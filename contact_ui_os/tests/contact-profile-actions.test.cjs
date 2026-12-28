const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/ContactProfilePage.ets'),'utf8')
function page(){
 const methods=source.slice(source.indexOf('  private open('),source.indexOf("  @Monitor('state.friends'"))
 const c={exports:{},$r:k=>k},calls=[]
 vm.runInNewContext(ts.transpileModule('class Page{'+methods+'};exports.Page=Page',{compilerOptions:{target:9,module:1}}).outputText,c)
 const p=new c.exports.Page();Object.assign(p,{accountId:'peer',isFriend:true,blockSheetOpen:false,state:{currentAccountId:'self',blockedAccountIds:[],name:()=> 'Public name',onSetBlocked:(...args)=>calls.push(args)}})
 return {p,calls}
}
test('Block opens confirmation with no write; cancel never calls SDK action',()=>{
 const {p,calls}=page();p.confirmBlock();assert.equal(p.blockSheetOpen,true);assert.equal(p.blockName,'Public name');assert.equal(calls.length,0)
 p.cancelBlock();p.performBlock();assert.equal(calls.length,0)
})
test('Block/Unblock uses captured target and performs at most one confirmed operation',()=>{
 for(const blocked of [false,true]){const {p,calls}=page();if(blocked)p.state.blockedAccountIds=['peer'];p.confirmBlock();p.performBlock();p.performBlock();assert.deepEqual(calls,[['peer',!blocked]]);assert.equal(p.blockSheetOpen,false)}
})
test('Unblock runs immediately without opening a confirmation sheet',()=>{
 const {p,calls}=page();p.state.blockedAccountIds=['peer'];p.confirmBlock()
 assert.equal(p.blockSheetOpen,false);assert.deepEqual(calls,[['peer',false]])
})
test('a lost friend relationship or changed login cannot confirm an old Block sheet',()=>{
 for(const cause of ['relation','login','target']){const {p,calls}=page();p.confirmBlock();if(cause==='relation')p.isFriend=false;else if(cause==='login')p.state.currentAccountId='other';else p.accountId='other-peer';p.performBlock();assert.equal(calls.length,0);assert.equal(p.blockSheetOpen,false)}
})

test('ComponentV2 native menu/sheet use explicit state callbacks, never a V1 $$this binding',()=>{
 assert.doesNotMatch(source, /\$\$this\./)
 assert.match(source, /bindMenu\(this\.showMenu/)
 assert.match(source, /bindSheet\(this\.blockSheetOpen/)
 assert.match(source, /onDisappear: \(\) => this\.showMenu = false/)
 assert.match(source, /onDisappear: \(\) => this\.cancelBlock\(\)/)
})

test('non-friend profile hides online and offline presence dots',()=>{
 const guards=source.match(/this\.isFriend && resolveContactOnline\(this\.state\.userStatuses, this\.accountId\)/g)??[]
 assert.equal(guards.length,4)
})
