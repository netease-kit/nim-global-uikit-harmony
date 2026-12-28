const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file=path.join(__dirname,'../src/main/ets/media/VoiceWaveformRules.ts')
function rules(){const m={exports:{}};vm.runInNewContext(ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:1,target:9}}).outputText,{exports:m.exports,Map,Promise,Error,Math,Number});return m.exports}
test('waveform rendering preserves silence and relative loudness without normalizing every message',()=>{
 const {voiceWaveformHeight,voiceWaveformBars}=rules()
 assert.equal(voiceWaveformHeight(0),1);assert.ok(voiceWaveformHeight(.5)>voiceWaveformHeight(.05));assert.equal(voiceWaveformHeight(NaN),1)
 const samples=Array.from({length:64},(_,i)=>i<32?.01:.5)
 const bars=voiceWaveformBars(samples,12);assert.equal(bars.length,12);assert.ok(bars[11]>bars[0]);assert.deepEqual(Array.from(voiceWaveformBars([],8)),Array(8).fill(0))
})
test('quiet amplitudes stay proportional and visible without filling the waveform',()=>{
 const {voiceWaveformHeight}=rules()
 assert.ok(voiceWaveformHeight(.01)<=1.5)
 assert.ok(voiceWaveformHeight(.02)<=5)
 assert.ok(voiceWaveformHeight(.04)<=8)
 assert.ok(voiceWaveformHeight(.6)>=20)
 assert.equal(voiceWaveformHeight(1),24)
 let previous=0
 for(let i=0;i<=100;i++){const height=voiceWaveformHeight(i/100);assert.ok(height>=previous&&height<=24);previous=height}
})
test('placeholder is stable for a message and uses the same count as the final real waveform',()=>{
 const {voicePlaceholderBars,voiceWaveformBarCount,voiceWaveformBars}=rules()
 for(const width of [16,35,80,147.5,256,330]){
  const count=voiceWaveformBarCount(width),a=Array.from(voicePlaceholderBars('same',count)),b=Array.from(voicePlaceholderBars('same',count))
  assert.deepEqual(a,b);assert.equal(a.length,count);assert.equal(voiceWaveformBars(Array(64).fill(.2),count).length,count)
  assert.ok(2*count+4*(count-1)<=width||count===1);assert.ok(width-(2*count+4*(count-1))<6)
 }
 assert.notDeepEqual(Array.from(voicePlaceholderBars('one',20)),Array.from(voicePlaceholderBars('two',20)))
})
test('waveform columns match SVG dimensions and halve density at the same width',()=>{
 const {voiceWaveformBarCount,VOICE_WAVEFORM_BAR_WIDTH,VOICE_WAVEFORM_BAR_GAP}=rules()
 assert.equal(VOICE_WAVEFORM_BAR_WIDTH,2);assert.equal(VOICE_WAVEFORM_BAR_GAP,4)
 assert.equal(voiceWaveformBarCount(158),27)
 assert.equal(voiceWaveformBarCount(80),14)
})
