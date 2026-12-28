const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root=path.join(__dirname,'../src/main/ets')
function logic(){const c={exports:{},Math,Number};vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(root,'media/VoiceWaveformRules.ts'),'utf8'),{compilerOptions:{module:1,target:9}}).outputText,c);return c.exports}
function body(){
 const source=fs.readFileSync(path.join(root,'view/VoiceMessageBody.ets'),'utf8')
 const begin=source.indexOf('  private synchronizeLoading('),end=source.indexOf('  @Computed get bars()')
 assert.ok(begin>=0&&end>begin,'loading lifecycle should be separate from playback progress')
 const frames=[],c={exports:{},...logic(),systemDateTime:{TimeType:{ACTIVE:0},getUptime:()=>1500},Curve:{EaseOut:0,EaseInOut:1},PlayMode:{Alternate:2},TimelineLayout:class{constructor(action){this.onIdle=action}}}
 vm.runInNewContext(ts.transpileModule('class Body{'+source.slice(begin,end)+'};exports.Body=Body',{compilerOptions:{module:1,target:9}}).outputText,c)
 const value=new c.exports.Body();Object.assign(value,{visible:true,viewportVisible:true,waveformWidth:80,waveformLoading:false,loadingHigh:false,waveformSettled:true,settlingHeights:[],loadingStartedAt:0,loadingGeneration:0,model:{audioWaveform:[],audioPositionMs:700,playing:true},drawingRatio:.2})
 value.getUIContext=()=>({postFrameCallback:frame=>frames.push(frame)})
 return {value,frames}
}
test('loading columns have equal phase differences and repeat a smooth full wave',()=>{
 const l=logic();assert.equal(typeof l.voiceLoadingDelay,'function')
 assert.equal(l.VOICE_LOADING_HALF_CYCLE_MS,600)
 for(let i=0;i<80;i++){
  const delta=((l.voiceLoadingDelay(i+1)-l.voiceLoadingDelay(i))%1200+1200)%1200
  assert.equal(delta,1140,'each next column advances by 60ms modulo the full 1200ms cycle')
  assert.equal(l.voiceLoadingDelay(i+20),l.voiceLoadingDelay(i))
 }
})
test('visible unresolved audio starts one native wave and switches to finite interpolation when ready',()=>{
 const {value:v,frames}=body();v.synchronizeLoading();assert.equal(v.waveformLoading,true);assert.equal(v.loadingHigh,false)
 v.synchronizeLoading();assert.equal(frames.length,1,'unrelated progress updates must not restart loading')
 frames.shift().onIdle();assert.equal(v.loadingHigh,true)
 assert.equal(v.barAnimation(1).iterations,-1);assert.equal(v.barAnimation(1).delay,-60)
 v.model.audioWaveform=[.01,.2];v.synchronizeLoading();assert.equal(v.waveformLoading,false);assert.equal(v.barAnimation(1).duration,240);assert.equal(v.barScale(),1)
 assert.equal(v.waveformSettled,false);assert.equal(frames.length,1);frames.shift().onIdle();assert.equal(v.waveformSettled,true)
 assert.equal(v.drawingRatio,.2);assert.equal(v.model.audioPositionMs,700);assert.equal(v.model.playing,true)
})
test('loading snapshot has a bounded repeating wave with exactly the same adjacent time shift',()=>{
 const l=logic();assert.equal(typeof l.voiceLoadingHeight,'function')
 for(let i=0;i<40;i++)for(let time=0;time<2400;time+=17){
  const h=l.voiceLoadingHeight(i,time);assert.ok(h>=4&&h<=18)
  assert.ok(Math.abs(h-l.voiceLoadingHeight(i+1,time-60))<1e-9)
  assert.ok(Math.abs(h-l.voiceLoadingHeight(i,time+1200))<1e-9)
 }
})
test('cache hits and late frame callbacks after completion, leaving screen or disposal never start the loop',()=>{
 const cached=body();cached.value.model.audioWaveform=[.1];cached.value.synchronizeLoading();assert.equal(cached.frames.length,0)
 for(const state of ['ready','hidden','disposed']){
  const {value:v,frames}=body();v.synchronizeLoading()
  if(state==='ready')v.model.audioWaveform=[.1]
  if(state==='hidden')v.viewportVisible=false
  if(state==='disposed')v.visible=false
  v.synchronizeLoading();frames.shift().onIdle();assert.equal(v.waveformLoading,false);assert.equal(v.loadingHigh,false)
 }
})
