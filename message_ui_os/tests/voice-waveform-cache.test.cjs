const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const settle=()=>new Promise(r=>setImmediate(r))
function harness(){
 let account='self',fd=0;const disk=new Map(),opened=new Map(),runs=[],context={cacheDir:'/cache'}
 class Control {cancelled=false;onCancel=()=>{};cancel(){this.cancelled=true;this.onCancel()}}
 const fileIo={OpenMode:{CREATE:1,TRUNC:2,READ_WRITE:4},statSync:p=>({size:disk.has(p)?disk.get(p).length:1000,mtime:1}),
 stat:async p=>{if(!disk.has(p))throw Error('missing');return {size:disk.get(p).length,mtime:1}},readText:async p=>disk.get(p),mkdir:async()=>{},accessSync:()=>true,
 open:async p=>{opened.set(++fd,p);return {fd}},write:async(f,text)=>disk.set(opened.get(f),text),close:async f=>opened.delete(f.fd),
 rename:async(a,b)=>{disk.set(b,disk.get(a));disk.delete(a)},listFile:async dir=>[...disk.keys()].filter(p=>p.startsWith(dir+'/')).map(p=>p.slice(dir.length+1)),unlink:async p=>disk.delete(p)}
 const stubs={'@nimkit-overseas/chat_core_os':{ChatCore:{sdk:{loginService:{getLoginUser:()=>account}}}},'@ohos.file.fs':{default:fileIo},'@ohos.file.hash':{default:{hash:async p=>p.includes('second')?'b'.repeat(32):'a'.repeat(32)}},
 './VoiceWaveformSampler':{VoiceAnalysisControl:Control,sampleVoiceWaveform:(path,control,onSamples)=>new Promise((resolve,reject)=>{control.onCancel=()=>reject(Error('cancelled'));runs.push({path,control,onSamples,resolve,reject})})}}
 const cache=new Map();function load(file){if(cache.has(file))return cache.get(file);const c={exports:{},require:id=>{if(stubs[id])return stubs[id];if(id==='./VoiceWaveformRules')return load('VoiceWaveformRules.ts');if(id.startsWith('@kit.')||id.includes('MessageModel'))return {};throw Error(id)},Promise,Map,Set,Error,Number,Math,Array,JSON,encodeURIComponent};vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/media',file),'utf8'),{compilerOptions:{module:1,target:9}}).outputText,c);cache.set(file,c.exports);return c.exports}
 const {VoiceWaveform}=load('VoiceWaveform.ets');const model=id=>({message:{messageType:2,messageClientId:id},audioWaveform:[],audioPositionMs:1000,playing:true})
 return {api:VoiceWaveform,context,model,runs,disk,opened,setAccount:v=>account=v,request:m=>VoiceWaveform.request(context,m,async()=>'/cache/voice.m4a'),data:{version:3,durationMs:4000,samples:Array(64).fill(.2)}}
}
test('one decoder serves repeated content; placeholder remains until complete and progress is untouched',async()=>{
 const h=harness(),a=h.model('a'),b=h.model('b'),releaseA=h.request(a),releaseB=h.request(b);await settle();assert.equal(h.runs.length,1)
 h.runs[0].onSamples(Array(64).fill(.1));assert.equal(a.audioWaveform.length,0,'partial analysis must not replace the placeholder')
 releaseA();h.runs[0].resolve(h.data);await settle();await settle();assert.equal(a.audioWaveform.length,0);assert.equal(b.audioWaveform.length,64);assert.equal(b.audioPositionMs,1000);assert.equal(b.playing,true)
 const c=h.model('c'),releaseC=h.request(c);await settle();assert.equal(c.audioWaveform.length,64);assert.equal(h.runs.length,1);assert.equal(h.disk.size,1);releaseB();releaseC();assert.equal(h.opened.size,0)
})
test('recorded peaks survive a restart through file cache and stay isolated between accounts',async()=>{
 const h=harness();await h.api.remember(h.context,'/cache/voice.m4a',4000,[0,.1,.5,0]);assert.equal(h.disk.size,1);h.api.clear()
 const own=h.model('own'),release=h.request(own);await settle();assert.equal(own.audioWaveform.length,64);assert.equal(h.runs.length,0);release()
 h.api.clear();h.setAccount('other');const other=h.model('other'),stop=h.request(other);await settle();assert.equal(other.audioWaveform.length,0);assert.equal(h.runs.length,1);stop();await settle()
})
test('playing audio cancels silent analysis, then visible work resumes when playback finishes',async()=>{
 const h=harness(),m=h.model('a'),stop=h.request(m);await settle();await h.api.block('playback',true);assert.equal(h.runs[0].control.cancelled,true);assert.equal(h.runs.length,1)
 await h.api.block('playback',false);await settle();assert.equal(h.runs.length,2);h.runs[1].resolve(h.data);await settle();stop()
})
test('logout and leaving the viewport invalidate asynchronous results and prevent cache writes',async()=>{
 for(const logout of [false,true]){const h=harness(),m=h.model('m'),stop=h.request(m);await settle();if(logout){h.api.clear();h.setAccount('other')}else stop();h.runs[0].resolve(h.data);await settle();assert.equal(m.audioWaveform.length,0);assert.equal(h.disk.size,0)}
})
test('a bubble reappearing while the old decoder is releasing restarts its pending analysis',async()=>{
 const h=harness(),a=h.model('a'),stop=h.request(a);await settle();h.runs[0].control.onCancel=()=>{};stop()
 const b=h.model('b'),release=h.request(b);await settle();h.runs[0].reject(Error('cancelled'));await settle();assert.equal(h.runs.length,2)
 h.runs[1].resolve(h.data);await settle();assert.equal(b.audioWaveform.length,64);release()
})
