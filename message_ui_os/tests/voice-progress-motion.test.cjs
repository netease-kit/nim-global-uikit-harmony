const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file=path.join(__dirname,'../src/main/ets/view/VoiceProgressMotion.ts');let logic={}
if(fs.existsSync(file)){const c={exports:{}};vm.runInNewContext(ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{target:9,module:1}}).outputText,c);logic=c.exports}
function motion(){assert.equal(typeof logic.VoiceProgressMotion,'function');return new logic.VoiceProgressMotion()}
test('the first confirmed sample snaps; regular native samples get a continuous overlapping linear interval',()=>{const m=motion();assert.equal(m.durationFor('a',true,0,1000),0);assert.ok(m.durationFor('a',true,.1,1100)>100);assert.ok(m.durationFor('a',true,.2,1350)>250)})
test('duplicate metadata notifications do not restart the same target or shorten the observed cadence',()=>{const m=motion();m.durationFor('a',true,.1,1000);assert.equal(m.durationFor('a',true,.1,1100),-1);assert.ok(m.durationFor('a',true,.2,1250)>250)})
test('stop, backward seek and switching messages reset immediately instead of animating stale positions',()=>{const m=motion();m.durationFor('a',true,.2,1000);m.durationFor('a',true,.4,1200);assert.equal(m.durationFor('a',false,0,1300),0);assert.equal(m.durationFor('a',true,.1,1400),0);assert.equal(m.durationFor('b',true,.1,1500),0);assert.equal(m.durationFor('b',true,0,1600),0)})
test('a long stall, invalid or backward clock and a view reset never leave a catch-up animation running',()=>{const m=motion();m.durationFor('a',true,.1,1000);assert.equal(m.durationFor('a',true,.2,4000),0);assert.equal(m.durationFor('a',true,.3,3000),0);m.reset();assert.equal(m.durationFor('a',true,.4,4100),0)})

test('fixed-width reveal keeps waveform bars stationary and exposes the confirmed fraction in either direction', () => {
  assert.equal(typeof logic.voiceWaveformRevealX, 'function')
  for (const width of [0, 1, 147.5, 280]) {
    for (const ratio of [0, 0.01, 0.25, 0.5, 0.99, 1]) {
      for (const rtl of [false, true]) {
        const maskX = logic.voiceWaveformRevealX(ratio, width, rtl)
        const contentX = -maskX
        assert.equal(maskX + contentX, 0, 'the bright bars stay aligned with the dim bars')
        const start = Math.max(0, maskX)
        const end = Math.min(width, maskX + width)
        assert.ok(Math.abs(end - start - width * ratio) < 1e-10, 'the reveal length equals confirmed progress')
        assert.equal(rtl ? end : start, rtl ? width : 0, 'reveal starts at the logical leading edge')
      }
    }
  }
})

test('voice animation changes only render transforms and never the measured waveform layout', () => {
  const body = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/VoiceMessageBody.ets'), 'utf8')
  const sizes = [...body.matchAll(/\.(?:width|height|constraintSize)\(([^\n]*)/g)].map(match => match[1]).join('\n')
  assert.doesNotMatch(sizes, /drawingRatio|revealX/, 'progress must not remeasure a clipping container on every animation frame')
  assert.match(body, /\.translate\(\{ x: -this\.revealX\(\)/, 'content counter-translates inside the fixed clipping container')
  assert.match(body, /\.translate\(\{ x: this\.revealX\(\)/, 'the clipping container moves on the render layer')
})

test('playback interpolates only to confirmed samples and never projects to the end of a clip',()=>{
 const m=new logic.VoicePlaybackTimeline()
 let p=m.plan('a',true,0,20000,1000);assert.equal(p.to,0);assert.equal(p.duration,0)
 for(let t=100;t<20000;t+=100){p=m.plan('a',true,t,20000,1000+t);assert.equal(p.restart,true);assert.equal(p.to,t/20000);assert.ok(p.duration>0&&p.duration<=180)}
 assert.equal(m.plan('a',true,19900,20000,21000).restart,false)
})
test('the exact tablet startup trace cannot project ahead and then rewind at half a second',()=>{
 const m=new logic.VoicePlaybackTimeline()
 const first=m.plan('trace',true,43,59882,90195633)
 assert.equal(first.to,43/59882)
 const next=m.plan('trace',true,291,59882,90196135)
 assert.equal(next.to,291/59882);assert.ok(next.to>=first.to);assert.ok(next.duration<=180)
})
test('late lower positions, zero and longer duration metadata cannot rewind the current playback',()=>{
 const m=new logic.VoicePlaybackTimeline();m.plan('a',true,1000,10000,1000)
 const advanced=m.plan('a',true,2000,10000,1100)
 for(const [position,duration] of [[1900,10000],[0,10000],[2000,11000]]){
  const p=m.plan('a',true,position,duration,1200);assert.equal(p.restart,false)
 }
 const next=m.plan('a',true,3000,11000,1300);assert.ok(next.to>=advanced.to)
})
test('explicit stop, replay, message switch and view recreation reset to the correct confirmed point',()=>{
 const m=new logic.VoicePlaybackTimeline();m.plan('a',true,5000,10000,1000)
 assert.equal(m.plan('a',false,0,0,1100).to,0)
 assert.equal(m.plan('a',true,0,10000,1200).to,0)
 assert.equal(m.plan('b',true,0,20000,1300).to,0)
 m.reset();const restored=m.plan('b',true,7000,20000,1400);assert.equal(restored.to,.35);assert.equal(restored.duration,0)
})
test('layout changes and duplicate samples never synthesize playback movement during a stall',()=>{
 const m=new logic.VoicePlaybackTimeline();m.plan('a',true,100,10000,1000)
 assert.equal(m.plan('a',true,100,10000,3000,true).restart,false)
 assert.equal(m.plan('a',true,100,11000,3100).restart,false)
 const next=m.plan('a',true,200,11000,3200);assert.equal(next.to,200/11000);assert.ok(next.duration<=180)
})
function voiceBody(model) {
 const src=fs.readFileSync(path.join(__dirname,'../src/main/ets/view/VoiceMessageBody.ets'),'utf8')
 const methods=src.slice(src.indexOf('  private synchronize('),src.indexOf('  private tint('))
 let now=1000
 const context={exports:{},systemDateTime:{TimeType:{ACTIVE:0},getUptime:()=>now},Curve:{Linear:0},voicePlaybackRatio:(a,b)=>a/b,voiceWaveformRevealX:()=>0,Direction:{Rtl:1}}
 vm.runInNewContext(ts.transpileModule('class Body{'+methods+'};exports.Body=Body',{compilerOptions:{target:9,module:1}}).outputText,context)
 const body=new context.exports.Body(),animations=[],frames=[]
 Object.assign(body,{visible:true,model,playback:new logic.VoicePlaybackTimeline(),motion:new logic.VoiceProgressMotion()})
 body.getUIContext=()=>({animateTo:(options,action)=>{animations.push(options);action()},postFrameCallback:frame=>frames.push(frame)})
 return {body,animations,frames,setNow:value=>{now=value}}
}
test('confirmed native playback wins over stale sending flags without scheduling a speculative endpoint',()=>{
 const {body,animations,frames,setNow}=voiceBody({message:{isSelf:true,sendingState:3,messageClientId:'saved'},playing:true,audioPositionMs:1000,audioDurationMs:20000,transferProgress:100})
 body.synchronize();assert.equal(body.uploading(),false);assert.equal(body.drawingRatio,.05);assert.equal(frames.length,0)
 setNow(1100);body.model.audioPositionMs=1100;body.synchronize();assert.equal(body.drawingRatio,.055);assert.equal(animations.at(-1).duration,100)
 body.model.playing=false;assert.equal(body.uploading(),false);body.model.transferProgress=50;assert.equal(body.uploading(),true)
})
test('native zero, incoming download notifications and an offscreen view do not advance or reset the cursor',()=>{
 const {body,animations,frames,setNow}=voiceBody({message:{isSelf:false,sendingState:3,messageClientId:'recv'},playing:true,audioPositionMs:0,audioDurationMs:10000,transferProgress:45})
 body.synchronize();assert.equal(body.drawingRatio,0);assert.equal(body.uploading(),false);assert.equal(frames.length,0)
 body.model.audioPositionMs=100;setNow(1100);body.synchronize();assert.equal(body.drawingRatio,.01)
 body.model.audioPositionMs=0;body.synchronize();assert.equal(body.drawingRatio,.01)
 body.visible=false;const before=animations.length;body.model.audioPositionMs=200;body.synchronize();assert.equal(animations.length,before)
})
