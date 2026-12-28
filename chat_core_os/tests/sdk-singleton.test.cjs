const fs=require('node:fs');const path=require('node:path');const vm=require('node:vm');const assert=require('node:assert/strict');
const ts=require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
const file=path.join(__dirname,'../src/main/ets/sdk/ChatCore.ets');
const registrations=[];let created=0;let destroyed=0;let finishDestroy;
const listeners=new Map();const sdk={loginService:{on:(name,fn)=>listeners.set(name,fn),off:(name,fn)=>{if(listeners.get(name)===fn)listeners.delete(name);}}};
const NIMSdk={registerCustomServices:(type,factory,id)=>registrations.push({type,id}),newInstance:()=>{created++;return sdk;},destroyInstance:()=>{destroyed++;return new Promise(resolve=>{finishDestroy=resolve;});}};
const provided={V2NIM_PROVIDED_SERVICE_MESSAGE:1,V2NIM_PROVIDED_SERVICE_USER:2,V2NIM_PROVIDED_SERVICE_FRIEND:3,V2NIM_PROVIDED_SERVICE_TEAM:4,V2NIM_PROVIDED_SERVICE_SEARCH:5,V2NIM_PROVIDED_SERVICE_SIGNALLING:6,V2NIM_PROVIDED_SERVICE_LOCAL_CONVERSATION:7,V2NIM_PROVIDED_SERVICE_CONVERSATION:8};
const status={V2NIM_LOGIN_STATUS_LOGOUT:0,V2NIM_LOGIN_STATUS_LOGINED:1};
function requireStub(name){if(name==='@nimsdk/nim')return {NIMSdk};if(name==='@nimsdk/base')return {LogLevel:{Debug:1,Warn:3},V2NIMProvidedServiceType:provided,V2NIMLoginStatus:status};return new Proxy({}, {get:()=>class {}});}
const output=ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020,experimentalDecorators:true}}).outputText;
const context={exports:{},require:requireStub,ObservedV2:cls=>cls,Trace:()=>{},console};vm.runInNewContext(output,context);const {ChatCore}=context.exports;
(async()=>{
 assert.throws(()=>ChatCore.sdk,/not been initialized/);
 ChatCore.initialize({}, {appKey:'a',localConversation:true});assert.equal(created,1);assert.equal(ChatCore.sdk,sdk);
 ChatCore.initialize({}, {appKey:'a',localConversation:true});assert.equal(created,1);
 assert.equal(registrations.filter(x=>x.type===7).length,1);assert.equal(registrations.filter(x=>x.type===8).length,0);
 assert.ok(registrations.every(x=>x.id==='novachat'));
 assert.throws(()=>ChatCore.initialize({}, {appKey:'other',localConversation:true}),/cannot change/);
 listeners.get('onLoginStatus')(1);assert.equal(ChatCore.loginState.status,1);listeners.get('onKickedOffline')({});assert.equal(ChatCore.loginState.kicked,true);
 const pending=ChatCore.destroy();
 assert.throws(()=>ChatCore.initialize({}, {appKey:'a',localConversation:true}),/destroy/);
 const again=ChatCore.destroy();assert.equal(destroyed,1);finishDestroy();await Promise.all([pending,again]);
 assert.equal(listeners.size,0);assert.throws(()=>ChatCore.sdk,/not been initialized/);
 ChatCore.initialize({}, {appKey:'a',localConversation:false});assert.equal(created,2);assert.equal(registrations.filter(x=>x.type===8).length,1);
 console.log('PASS: SDK singleton, service-mode exclusivity, listeners, and destroy concurrency');
})().catch(error=>{console.error(error);process.exitCode=1;});
