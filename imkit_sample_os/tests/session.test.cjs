const fs=require('node:fs'),vm=require('node:vm'),path=require('node:path'),assert=require('node:assert/strict');
const ts=require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
let resolveSave,saveFailure=false,clearFailure=false,logged=false,clears=0;
const AccountAuth={restore:()=>undefined,save:()=>saveFailure?Promise.reject(Error('disk')):new Promise(r=>resolveSave=r),clear:async()=>{clears++;if(clearFailure)throw Error('disk')}};
const ChatCore={loginState:{kicked:false},sdk:{loginService:{login:async()=>{logged=true},logout:async()=>{logged=false}}}};
const c={exports:{},require:n=>n.includes('chat_core')?{ChatCore}:n.includes('AccountAuth')?{AccountAuth}:{AppConfig:{}},ObservedV2:x=>x,Trace:()=>{},console};
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/auth/SessionState.ets'),'utf8'),{compilerOptions:{module:1,target:7,experimentalDecorators:true}}).outputText,c);
const {SessionState}=c.exports,tick=()=>new Promise(r=>setImmediate(r));
(async()=>{
 const s=new SessionState();const pending=s.login({}, {imAccid:'a',imToken:'t'});await tick();const kicked=s.invalidate({});assert.equal(s.busy,true);await assert.rejects(s.login({}, {imAccid:'new',imToken:'t'}),/busy/);resolveSave();await Promise.allSettled([pending,kicked]);assert.equal(s.ready,false);assert.equal(s.accountId,'');assert.ok(clears>0);
 const a=new SessionState();saveFailure=true;await assert.rejects(a.login({}, {imAccid:'a',imToken:'t'}));assert.equal(logged,false);assert.equal(a.ready,false);
 const b=new SessionState();b.ready=true;b.accountId='a';clearFailure=true;await assert.rejects(b.logout({}));assert.equal(b.ready,false);assert.equal(b.accountId,'');assert.equal(logged,false);
 console.log('PASS: kicked-during-save cannot restore session; persistence failure rolls SDK back; logout memory converges');
})().catch(e=>{console.error(e);process.exitCode=1});
