const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const root = path.join(__dirname, '../src/main/ets')
function fixture(file, methods, extras = {}) {
  const source = fs.readFileSync(path.join(root,file),'utf8')
  const bodies = methods.map(name => {
    const start = source.indexOf(`  private ${name}(`)
    assert.ok(start>=0, name)
    return source.slice(start,source.indexOf('\n  }',start)+4).replace('private ','')
      .replace(/\b(Column|Row)\(([^)]*)\)\s*\{/g,'$1($2); {').replace(/\}\s*\./g,'}; Style.')
  }).join('\n')
  const style = new Proxy({}, {get: () => () => style})
  const c = {exports:{}, $r:key=>key, Column:()=>style, Row:()=>style, Style:style,
    ...extras}
  vm.runInNewContext(ts.transpileModule(`class Page {${bodies}}; exports.Page=Page`,{compilerOptions:{target:9,module:1}}).outputText,c)
  return new c.exports.Page()
}
test('fixed action slots exchange Copy and Delete without promoting secondary actions for media', () => {
  for (const copy of [false,true]) {
    const events=[], actions=[]
    const p=fixture('view/MessageActions.ets',['primaryContent','secondaryContent','menuHeight','secondaryHeight'],{
      canCopy:()=>copy, canSelect:()=>true,canSave:()=>true
    })
    p.model={selectable:true,message:{messageType:copy?0:1}};p.session={inputAllowed:true};p.state={sdkReady:true}
    p.replyAllowed=()=>true;p.forwardAllowed=()=>true;p.recallAllowed=()=>false
    p.action=(label,icon,enabled,callback)=>actions.push({label,callback})
    p.onCopy=()=>events.push('copy');p.onDelete=()=>events.push('delete')
    p.primaryContent()
    assert.deepEqual(actions.map(x=>x.label),copy?['app.string.os_msg_reply','app.string.os_msg_forward','app.string.os_msg_copy','app.string.os_more']:['app.string.os_msg_reply','app.string.os_msg_forward','app.string.os_more'])
    assert.equal(p.menuHeight(),32+48*actions.length)
    if(copy)actions[2].callback()
    actions.length=0;p.secondaryContent()
    assert.equal(actions[0].label,'app.string.os_delete');assert.equal(actions.some(x=>x.label==='app.string.os_msg_copy'),false)
    actions[0].callback();assert.deepEqual(events,copy?['copy','delete']:['delete'])
    assert.equal(p.secondaryHeight(),30+48*actions.length)
  }
})
