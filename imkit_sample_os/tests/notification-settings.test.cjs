const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function fixture(){let account='me';const data=new Map(),store={getSync:(k,d)=>data.get(k)??d,putSync:(k,v)=>data.set(k,v),flush:async()=>{}}
 const sdk={loginService:{getLoginUser:()=>account},settingService:{getDndConfig:async()=>({dndOn:false,showDetail:true}),setDndConfig:async()=>{}}}
 const c={exports:{},require:name=>name==='@kit.ArkData'?{preferences:{getPreferencesSync:()=>store}}:{ChatCore:{sdk}}}
 vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/state/NotificationSettings.ets'),'utf8').replace(/@(?:Trace|ObservedV2)\s*/g,''),{compilerOptions:{module:1,target:9}}).outputText,c)
 return{state:c.exports.NotificationSettings.shared,sdk,store,switchAccount:()=>account='other'} }
test('notification changes move immediately and failed SDK updates roll back instead of flashing unrelated switches',async()=>{
 const h=fixture();await h.state.load({});let reject
 h.sdk.settingService.setDndConfig=()=>new Promise((_,r)=>reject=r)
 const request=h.state.change('enabled',false);assert.equal(h.state.enabled,false);assert.equal(h.state.busy,true)
 reject(Error('offline'));await request;assert.equal(h.state.enabled,true);assert.equal(h.state.busy,false);assert.equal(h.state.failed,true)
})
test('same-value native isOn feedback never sends another SDK write',async()=>{
 const h=fixture();await h.state.load({});let calls=0;h.sdk.settingService.setDndConfig=async()=>calls++
 await h.state.change('enabled',true);await h.state.change('preview',true);assert.equal(calls,0)
})
test('notification settings invalidation prevents an old account response from changing the current view',async()=>{
 const h=fixture();await h.state.load({});let release
 h.sdk.settingService.setDndConfig=()=>new Promise(r=>release=r)
 const request=h.state.change('preview',false);h.switchAccount();h.state.invalidate();release();await request
 assert.equal(h.state.loaded,false);assert.equal(h.state.busy,false);assert.equal(h.state.preview,true)
})

test('an SDK DND snapshot without showDetail keeps the default preview enabled',async()=>{
 const h=fixture();h.sdk.settingService.getDndConfig=async()=>({dndOn:false});await h.state.load({})
 assert.equal(h.state.loaded,true);assert.equal(h.state.preview,true)
})
