const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function harness({active=false,failPlay=false,hold=false,failPrepare=false,duration=4000}={}){
 const calls=[],players=[],timers=new Map();let timer=0,fd=0,live=0,maximum=0
 const create=async()=>{
  live++;maximum=Math.max(maximum,live);const handlers={};let time=0
  const player={duration,get currentTime(){return time},on:(k,fn)=>{handlers[k]=fn},release:async()=>{live--;calls.push('release')},
   prepare:async()=>{if(failPrepare)throw Error('prepare failed');await Promise.resolve();handlers.stateChange('prepared')},setVolume:n=>calls.push(['volume',n]),
   seek:(n)=>{time=n;Promise.resolve().then(()=>handlers.seekDone(n))},
   play:async()=>{calls.push('play');if(failPlay)throw Error('play failed');if(hold)return;await new Promise(r=>setImmediate(r));time+=500;handlers.amplitudeUpdate([time/10000])},
   set fdSrc(value){calls.push(['fd',value.fd]);Promise.resolve().then(()=>handlers.stateChange('initialized'))}}
  players.push({player,handlers});return player
 }
 const session={isAudioSessionActivated:()=>active,activateAudioSession:async strategy=>calls.push(['session',strategy.concurrencyMode]),deactivateAudioSession:async()=>calls.push('session-release')}
 const stubs={'@kit.MediaKit':{media:{createAVPlayer:create,SeekMode:{SEEK_CLOSEST:2}}},
 '@kit.AudioKit':{audio:{getAudioManager:()=>({getSessionManager:()=>session}),AudioConcurrencyMode:{CONCURRENCY_MIX_WITH_OTHERS:1},AudioEffectMode:{EFFECT_NONE:0},InterruptHint:{INTERRUPT_HINT_NONE:0}}},
 '@ohos.file.fs':{default:{OpenMode:{READ_ONLY:0},open:async()=>({fd:++fd}),statSync:()=>({size:12000}),close:async()=>calls.push('close')}}}
 const cache=new Map()
 function load(name){if(cache.has(name))return cache.get(name);const c={exports:{},require:id=>{if(stubs[id])return stubs[id];if(id==='./VoiceSampleWindows')return load('VoiceSampleWindows.ts');throw Error('Unexpected '+id)},Promise,Error,Map,Set,Number,Math,Array,setTimeout:fn=>{timers.set(++timer,fn);return timer},clearTimeout:id=>timers.delete(id)};vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/media',name),'utf8'),{compilerOptions:{module:1,target:9}}).outputText,c);cache.set(name,c.exports);return c.exports}
 const module=load('VoiceWaveformSampler.ets');return {...module,calls,players,timers,get live(){return live},get maximum(){return maximum}}
}
test('sparse sampler mutes every fresh renderer, seeks bounded windows and releases all resources',async()=>{
 const h=harness(),updates=[],data=await h.sampleVoiceWaveform('/cache/voice.m4a',new h.VoiceAnalysisControl(),v=>updates.push(v))
 assert.equal(data.version,3);assert.equal(data.durationMs,4000);assert.equal(data.samples.length,64);assert.equal(updates.length,1)
 assert.ok(data.samples.at(-1)>data.samples[0]);assert.ok(h.maximum<=4);assert.equal(h.live,0);assert.equal(h.timers.size,0)
 assert.equal(h.calls.filter(x=>Array.isArray(x)&&x[0]==='volume'&&x[1]===0).length,h.players.length)
 assert.equal(h.calls.filter(x=>x==='close').length,h.players.length);assert.equal(h.calls.at(-1),'session-release')
})
test('sampler leaves an existing application audio session unchanged',async()=>{
 const h=harness({active:true});await h.sampleVoiceWaveform('/file',new h.VoiceAnalysisControl(),()=>{});assert.equal(h.calls.includes('session-release'),false);assert.equal(h.calls.some(x=>Array.isArray(x)&&x[0]==='session'),false)
})
test('prepared duration starts other windows before the first amplitude callback arrives',async()=>{
 const h=harness({hold:true}),control=new h.VoiceAnalysisControl()
 const job=h.sampleVoiceWaveform('/file',control,()=>{}),rejection=assert.rejects(job)
 await new Promise(r=>setImmediate(r))
 const started=h.players.length
 control.cancel();await rejection
 assert.equal(started,4,'four windows should already be waiting for amplitude instead of only the first one')
 assert.equal(h.live,0);assert.equal(h.timers.size,0)
})
test('user activity cancellation joins and releases every active window before returning',async()=>{
 const h=harness({hold:true}),control=new h.VoiceAnalysisControl(),updates=[]
 const job=h.sampleVoiceWaveform('/file',control,v=>updates.push(v));const rejection=assert.rejects(job);await new Promise(r=>setImmediate(r));control.cancel();await rejection
 for(const p of h.players)p.handlers.amplitudeUpdate([1]);assert.equal(updates.length,0);assert.equal(h.live,0);assert.equal(h.calls.at(-1),'session-release')
})
test('timeout and player failure also release the mix session and descriptors',async()=>{
 for(const failPlay of [false,true]){const h=harness({hold:!failPlay,failPlay});const job=h.sampleVoiceWaveform('/file',new h.VoiceAnalysisControl(),()=>{});const rejection=assert.rejects(job);await new Promise(r=>setImmediate(r));if(!failPlay)[...h.timers.values()][0]();await rejection;assert.equal(h.live,0);assert.equal(h.calls.at(-1),'session-release')}
})
test('failure before duration is available rejects without leaving the preparation gate pending',async()=>{
 for(const options of [{failPrepare:true},{duration:0}]){
  const h=harness(options)
  await assert.rejects(h.sampleVoiceWaveform('/file',new h.VoiceAnalysisControl(),()=>{}))
  assert.equal(h.live,0);assert.equal(h.timers.size,0);assert.equal(h.calls.at(-1),'session-release')
 }
})
