const fs = require('node:fs'), vm = require('node:vm'), assert = require('node:assert/strict')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file = require('node:path').join(__dirname, '../src/main/ets/view/TimelineRows.ets')
const source = ts.transpileModule(fs.readFileSync(file, 'utf8'), {compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText
const ctx = {exports:{}, ObservedV2: value => value, Trace: () => {}}; vm.runInNewContext(source, ctx)
const {timelineRows,displayTimelineRows} = ctx.exports
const photo = (id,sender='peer',time=1000,extra={}) => ({message:{messageClientId:id,senderId:sender,createTime:time,messageType:1,sendingState:1,isSelf:false},...extra})
const a=photo('a'),b=photo('b'),text=photo('text','peer',1000),c=photo('c'),d=photo('d','other')
text.message.messageType=0
const messages=[a,b,text,c,d]
let rows=timelineRows(messages)
assert.equal(rows.length,5,'consecutive images remain independently visible')
rows.forEach((row,index)=>{assert.equal(row.models.length,1);assert.equal(row.models[0],messages[index]);assert.equal(row.startIndex,index);assert.ok(row.contains(messages[index].message.messageClientId))})
for(const selection of [true,false]) for(const expanded of [[],['a']]) {
 const visible=displayTimelineRows(messages,expanded,selection)
 assert.equal(visible.length,5)
 visible.forEach((row,index)=>assert.equal(row.models[0],messages[index]))
}
assert.equal(messages.length,5);assert.equal(a.message.messageType,1)
console.log('PASS independent image rows: original identity/order, per-message actions and stable locate indexes')
