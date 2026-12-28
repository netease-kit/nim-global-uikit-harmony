const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js'),c={exports:{}}
vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/media/VoiceSampleWindows.ts'),'utf8'),{compilerOptions:{module:1,target:9}}).outputText,c)
test('1 to 60 second clips use bounded time windows covering the complete recording',()=>{
 for(let seconds=1;seconds<=60;seconds++){
  const positions=c.exports.voiceSampleWindows(seconds*1000);assert.ok(positions.length>=4&&positions.length<=24)
  assert.ok(positions.every((p,i)=>p>=0&&p<=seconds*1000-700&&(i===0||p>=positions[i-1])))
  assert.ok(positions[0]<seconds*1000/positions.length);assert.ok(positions.at(-1)>=seconds*1000-700-seconds*1000/positions.length)
 }
 assert.ok(new Set(c.exports.voiceSampleWindows(1000)).size<4,'overlapping short-clip windows are analyzed once')
})
test('sparser design lowers actual analysis windows without depending on viewport or language',()=>{
 assert.equal(c.exports.voiceSampleWindows(1000).length,4)
 assert.equal(c.exports.voiceSampleWindows(10000).length,10)
 assert.equal(c.exports.voiceSampleWindows(60000).length,24)
 for(const duration of [NaN,0,-1,100,1000000]){
  const windows=c.exports.voiceSampleWindows(duration)
  assert.ok(windows.length>=4&&windows.length<=24)
  assert.ok(windows.every(Number.isFinite))
 }
})
test('interpolation preserves falling levels and silence without introducing unrelated peaks',()=>{
 const values=Array.from(c.exports.interpolateVoicePeaks([0,.02,.15,.6,.04,0]));assert.equal(values.length,64);assert.ok(values[35]>.5);assert.ok(values[50]<.1);assert.equal(values[63],0);assert.ok(values.every(v=>v>=0&&v<=.6))
})
