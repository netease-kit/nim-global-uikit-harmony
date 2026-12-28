const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const test=require('node:test'),assert=require('node:assert/strict')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/ChatPage.ets'),'utf8')
const position=fs.readFileSync(path.join(__dirname,'../src/main/ets/logic/TimelinePosition.ets'),'utf8')
const ctx={exports:{}};vm.runInNewContext(ts.transpileModule(position,{compilerOptions:{module:1,target:7}}).outputText,ctx)
const {TimelinePosition}=ctx.exports
function handler(timeline){
 const method=source.match(/private onTimelineRowAreaChanged\([^)]*\): void \{([\s\S]*?)\n  \}/)
 assert.ok(method,'the complete timeline row needs its own area-change handler')
 const body=ts.transpileModule(`function changed(oldArea,area){${method[1]}}`,{compilerOptions:{target:7}}).outputText
 const c={};vm.runInNewContext(body,c)
 return (before,after)=>c.changed.call({viewportChanged:()=>timeline.viewportChanged()},before,after)
}
test('a previously rendered earlier row gaining comments keeps the bottom reader following',()=>{
 const p=new TimelinePosition();p.reset();p.messagesChanged('last',false,5);p.complete()
 handler(p)({height:48,width:388},{height:88,width:388})
 assert.equal(p.pendingLatest,true)
})
test('the same earlier-row resize cannot pull a history reader or search anchor to latest',()=>{
 const p=new TimelinePosition();p.reset();p.complete();p.observeUserPosition(false)
 handler(p)({height:48,width:388},{height:88,width:388});assert.equal(p.hasPending,false)
 p.requestAnchor('target');handler(p)({height:48,width:388},{height:88,width:388})
 assert.equal(p.anchorId,'target');assert.equal(p.pendingLatest,false)
})
test('scrolling only changes row position and does not create a size-follow loop',()=>{
 const p=new TimelinePosition();p.reset();p.complete()
 handler(p)({height:88,width:388,globalPosition:{y:10}},{height:88,width:388,globalPosition:{y:-30}})
 assert.equal(p.hasPending,false)
})
