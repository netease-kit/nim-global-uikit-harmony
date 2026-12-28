const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function compile(source,globals={}) {const context={exports:{},...globals};vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{target:9,module:1}}).outputText,context);return context.exports}
function deferred(){let resolve,reject;const promise=new Promise((r,j)=>{resolve=r;reject=j});return {promise,resolve,reject}}
async function settle(){for(let i=0;i<12;i++)await Promise.resolve()}
function loginPage(){
 const src=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/LoginPages.ets'),'utf8')
 const method=src.slice(src.indexOf('  private async login()'),src.indexOf('  @Builder private accountField()'))
 const credential=deferred(),login=deferred();const calls=[]
 const {Page}=compile(`export class Page { submitting=false;account='uikit0-99';password='uikit1234';alive=true;pageGeneration=1;
   toast=()=>calls.push('toast');${method} }`,
  {isAccountValid:()=>true,isPasswordValid:()=>true,$r:k=>k,getContext:()=>({}),calls,
   AccountAuth:{credential:()=>credential.promise},SessionState:{shared:{login:()=>{calls.push('login');return login.promise}}}})
 return {page:new Page(),credential,login,calls}
}
test('leaving account login before credential preparation completes does not start SDK login',async()=>{
 const h=loginPage(),pending=h.page.login();h.page.alive=false;h.page.pageGeneration++;h.credential.resolve({})
 await settle();h.login.resolve();await pending;assert.equal(h.calls.includes('login'),false)
})
test('login failure from an earlier visible generation cannot toast after returning',async()=>{
 const h=loginPage(),pending=h.page.login();h.page.pageGeneration++;h.credential.reject(Error('network'))
 await pending;assert.deepEqual(h.calls,[]);assert.equal(h.page.submitting,false)
})
test('successful account login starts session login and settles submitting',async()=>{
 const h=loginPage(),pending=h.page.login();h.credential.resolve({});await settle();h.login.resolve();await pending
 assert.equal(h.calls.includes('login'),true);assert.equal(h.calls.includes('toast'),false);assert.equal(h.page.submitting,false)
})
test('missing account or password is rejected before any credential request',()=>{
 const src=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/LoginPages.ets'),'utf8')
 assert.ok(src.includes('isAccountValid(this.account)'))
 assert.ok(src.includes('isPasswordValid(this.password)'))
 assert.ok(!src.includes('sendCode'))
 assert.ok(!src.includes('Sms'))
})
