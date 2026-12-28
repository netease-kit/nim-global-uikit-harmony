const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const test = require('node:test'), assert = require('node:assert/strict')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function setup(failFrame = false, packWait) {
  const exists = new Set(['/cache/photo.jpg','/cache/video.mp4','file://media/photo'])
  const closed = [], calls = [], released = []; let fd = 0
  const files = { OpenMode: { READ_ONLY: 0, READ_WRITE: 1, CREATE: 2, TRUNC: 4 },
    accessSync: value => exists.has(value), statSync: () => ({size: 512}),
    openSync: (value, mode) => { calls.push(['open',value]); if(mode & 2) exists.add(value); return {fd: ++fd} }, closeSync: value => closed.push(value), unlinkSync: value => exists.delete(value), renameSync: (from,to) => { calls.push(['rename',from,to]); exists.delete(from); exists.add(to) } }
  const generator = { fdSrc: undefined, fetchFrameByTime: async (...args) => {
    calls.push(['frame',...args]); if(failFrame) throw Error('frame'); return {release: async () => released.push('pixel')}
  }, release: async () => released.push('generator') }
  const packer = {packToFile: async (...args) => { calls.push(['pack',...args]); if(packWait) await packWait },release: async () => released.push('packer')}
  const mocks = {'@ohos.file.fs':{default:files},'@kit.CoreFileKit':{fileUri:{getUriFromPath:p=>'file://'+p}},
    '@kit.MediaKit':{media:{createAVImageGenerator: async () => generator,AVImageQueryOptions:{AV_IMAGE_QUERY_NEXT_SYNC:0}}},
    '@kit.ImageKit':{image:{createImagePacker:() => packer}}}
  const c = {exports:{},require:name=>mocks[name]}
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/view/MediaDisplaySource.ets'),'utf8'),{compilerOptions:{module:1,target:7}}).outputText,c)
  return {...c.exports,closed,calls,released,exists}
}
test('only accessible local files become image URIs, existing content URIs retain their identity', () => {
  const p=setup()
  assert.equal(p.localMediaDisplayUri('/cache/photo.jpg'),'file:///cache/photo.jpg')
  assert.equal(p.localMediaDisplayUri('file://media/photo'),'file://media/photo')
  assert.equal(p.localMediaDisplayUri('/other-device/missing.jpg'),'')
  assert.equal(p.localMediaDisplayUri('https://cdn/image.jpg'),'')
})
test('video legacy fallback is a frame URL and never a video stream rendered as an image', () => {
  const p=setup()
  assert.equal(p.videoFrameFallbackUrl('https://cdn/video.mp4?signature=x'),'https://cdn/video.mp4?signature=x&vframe=1')
  assert.equal(p.videoFrameFallbackUrl('https://cdn/video.mp4'),'https://cdn/video.mp4?vframe=1')
  assert.equal(p.videoFrameFallbackUrl('/cache/video.mp4'),'')
})
test('local video thumbnail extracts the first sync frame and releases all media/file resources', async () => {
  const p=setup();const result=await p.localVideoThumbnail('/cache/video.mp4','/cache','message-1',200,150)
  assert.match(result,/^file:\/\/\/cache\/os-video-/)
  assert.equal(p.calls.find(c=>c[0]==='frame')[1],0)
  assert.equal(p.closed.length,2)
  assert.deepEqual(p.released.sort(),['generator','packer','pixel'])
})
test('a local frame failure yields no bogus video image and closes generator plus source fd', async () => {
  const p=setup(true);assert.equal(await p.localVideoThumbnail('/cache/video.mp4','/cache','message-1',200,150),'')
  assert.equal(p.closed.length,1);assert.deepEqual(p.released,['generator'])
})

test('concurrent local covers wait for one completed atomic file instead of reading an in-progress JPEG', async () => {
 let finish; const wait=new Promise(resolve=>finish=resolve);const p=setup(false,wait)
 const first=p.localVideoThumbnail('/cache/video.mp4','/cache','same-message',200,150)
 for(let i=0;i<10&&!p.calls.some(c=>c[0]==='pack');i++)await Promise.resolve()
 assert.ok(p.calls.some(c=>c[0]==='pack'))
 let secondDone=false
 const second=p.localVideoThumbnail('/cache/video.mp4','/cache','same-message',200,150).then(value=>{secondDone=true;return value})
 for(let i=0;i<10;i++)await Promise.resolve()
 assert.equal(secondDone,false,'a pending pack must not be published as a cached image')
 assert.equal(p.calls.filter(c=>c[0]==='pack').length,1,'same-key requests share work')
 finish();const a=await first,b=await second;assert.equal(a,b)
 assert.equal(p.calls.filter(c=>c[0]==='rename').length,1)
 assert.ok(p.calls.find(c=>c[0]==='open' && c[1].includes('os-video-'))[1].endsWith('.tmp'))
 assert.equal([...p.exists].filter(x=>x.endsWith('.tmp')).length,0)
})
