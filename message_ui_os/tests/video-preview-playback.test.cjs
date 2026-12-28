const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function load(file,extra={}){const c={exports:{},require:()=>({}),...extra};vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/view',file),'utf8'),{compilerOptions:{target:9,module:1}}).outputText,c);return c.exports}
test('portrait and landscape preview frames preserve attachment ratio inside available area and clocks never become negative',()=>{
 const {videoPreviewSize,videoPreviewClock}=load('VideoPreviewPresentation.ts')
 for(const [w,h] of [[402,604],[1920,1080],[1080,1920],[100,100]]){
  const f=videoPreviewSize(w,h,402,700);assert.ok(f.width<=402&&f.height<=700);assert.ok(Math.abs(f.width/f.height-w/h)<1e-9)
 }
 assert.equal(videoPreviewClock(25),'0:25');assert.equal(videoPreviewClock(61),'1:01');assert.equal(videoPreviewClock(-1),'0:00')
})
test('video preview uses one native player, applies seek only on release and pauses when inactive',()=>{
 let source=fs.readFileSync(path.join(__dirname,'../src/main/ets/view/MediaPreviewVideo.ets'),'utf8').split('  @Builder')[0]+'\n}'
 source=source.replace('@ComponentV2','').replace('export struct','export class').replace(/@(?:Param|Local|Require|Event)\s*/g,'').replace(/@Monitor\([^\n]+\)\s*/g,'')
 const calls=[],native={pause:()=>calls.push('pause'),start:()=>calls.push('start'),setCurrentTime:v=>calls.push(['seek',v])}
 const c={exports:{},require:()=>({}),VideoController:class{constructor(){return native}},SeekMode:{Accurate:1},SliderChangeMode:{Begin:0,Moving:1,End:2,Click:3}}
 vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{target:9,module:1}}).outputText,c)
 const v=new c.exports.MediaPreviewVideo();v.ready=true;v.duration=25;v.positionSeconds=25;v.toggle()
 assert.deepEqual(calls,[['seek',0],'start']);calls.length=0
 v.seek(10,1);assert.equal(calls.length,0);v.seek(10,2);assert.deepEqual(calls,[['seek',10]])
 v.active=false;v.visibilityChanged();assert.equal(v.playing,false);v.toggle();assert.equal(calls.at(-1),'pause');v.started();assert.equal(v.playing,false);assert.equal(calls.at(-1),'pause')
 v.active=true;v.visibilityChanged();assert.equal(calls.at(-1),'start','visible prepared video starts without a tap')
 v.active=false;v.ready=false;calls.length=0;v.prepared({duration:42});assert.equal(calls.at(-1),'pause');assert.equal(v.duration,42)
 calls.length=0;v.active=true;v.prepared({duration:42});assert.equal(calls.at(-1),'start','initial visible preparation autoplays')
})
