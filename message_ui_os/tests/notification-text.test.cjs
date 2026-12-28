const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function compile(s,globals={}){const c={exports:{},...globals};vm.runInNewContext(ts.transpileModule(s,{compilerOptions:{target:9,module:1}}).outputText,c);return c.exports}
const base=path.resolve(__dirname,'../../chat_core_os/src/main/resources')
const enums=compile(fs.readFileSync(path.resolve(__dirname,'../../../base/src/main/ets/nim/sdk/message/Attachment.ts'),'utf8'),{require:()=>({})})
const file=path.resolve(__dirname,'../src/main/ets/view/NotificationText.ts')
const logic=fs.existsSync(file)?compile(fs.readFileSync(file,'utf8'),{require:()=>enums}):{}
function format(lang='base') {const rows=JSON.parse(fs.readFileSync(path.join(base,lang,'element/string.json'),'utf8')).string;const map=new Map(rows.map(x=>[x.name,x.value]));return (key,args=[])=>{assert.ok(map.has(key),'missing '+lang+' '+key);let s=map.get(key);args.forEach((x,i)=>{s=s.replaceAll('%'+(i+1)+'$s',x)});return s}}
const name=id=>({a:'Alice',b:'Bob',me:'You'})[id]||id||'Member'
const msg=(type,extra={})=>({messageType:5,senderId:'a',text:'',attachment:{type,targetIds:['b','me'],...extra}})
function text(message,lang='base'){assert.equal(typeof logic.notificationText,'function');return logic.notificationText(message,name,format(lang))}
test('SDK attachments produce readable invite/join/leave events even when message.text is empty',()=>{
 assert.match(text(msg(0)),/Alice.*invited.*Bob.*You/)
 assert.match(text(msg(1)),/Removed.*Bob.*You/)
 assert.match(text(msg(2)),/Alice.*left/)
 assert.match(text(msg(4)),/Alice.*disbanded/)
 assert.match(text(msg(6)),/Alice.*ownership.*Bob/)
})
test('all ordinary and super-team notification variants use matching semantics',()=>{
 for(const [a,b] of [[0,401],[1,402],[2,403],[3,404],[4,405],[5,410],[6,406],[7,407],[8,408],[9,411],[10,409]])assert.equal(text(msg(a)),text(msg(b)))
})
test('false and zero mute/permission values are meaningful rather than missing',()=>{
 assert.match(text(msg(10,{chatBanned:false})),/unmuted/i)
 assert.match(text(msg(10,{chatBanned:true})),/muted/i)
 assert.match(text(msg(3,{updatedTeamInfo:{chatBannedMode:0}})),/unmuted/i)
 assert.match(text(msg(3,{updatedTeamInfo:{inviteMode:0}})),/administrators/)
 assert.match(text(msg(3,{updatedTeamInfo:{joinMode:0}})),/without approval/)
})
test('group metadata and legacy lastOpt extensions are formatted without changing SDK objects',()=>{
 const m=msg(3,{updatedTeamInfo:{name:'New name'}}),before=JSON.stringify(m)
 assert.match(text(m),/New name/);assert.equal(JSON.stringify(m),before)
 for(const ext of [{lastOpt:'yxAllowAt',yxAllowAt:'all'},{lastOpt:'yxMessageTop',yxMessageTop:{operation:0}},{lastOpt:'yxAllowTop',yxAllowTop:'all'}])assert.ok(text(msg(3,{updatedTeamInfo:{serverExtension:JSON.stringify(ext)}})).length>10)
 assert.doesNotThrow(()=>text(msg(3,{updatedTeamInfo:{serverExtension:'{bad'}})))
})
test('unknown and absent attachments and blank tips never create empty rows or leak raw payloads',()=>{
 for(const m of [{messageType:5,senderId:'a'},msg(999),msg(3),{messageType:10,text:''},{messageType:5,attachment:{raw:'secret payload'}}]){const s=text(m);assert.ok(s.trim());assert.ok(!s.includes('undefined'));assert.ok(!s.includes('secret payload'))}
 assert.equal(text({messageType:10,text:'Custom tip'}),'Custom tip')
 assert.equal(text({messageType:5,text:'Server message',attachment:{type:999}}),'Server message')
})
test('all notice branches have complete English, Arabic and Chinese resources',()=>{
 const cases=[...Array.from({length:11},(_,i)=>msg(i)),...['name','announcement','intro','avatar','inviteMode','updateInfoMode','chatBannedMode','agreeMode','joinMode','serverExtension'].map(k=>msg(3,{updatedTeamInfo:{[k]:k.endsWith('Mode')?0:'x'}}))]
 for(const lang of ['base','ar','zh_CN'])for(const m of cases){const s=text(m,lang);assert.ok(s.trim());assert.ok(!/%\d+\$s/.test(s))}
})

test('missing target IDs never attribute kicks or ownership changes to the sender',()=>{
 for(const type of [1,6,7,8,10,402,406,407,408,409]) assert.match(text(msg(type,{targetIds:[]})),/updated the group/)
})
test('incomplete or unknown legacy extensions do not invent unpin or administrator-only events',()=>{
 const invalid=[{lastOpt:'yxMessageTop'},{lastOpt:'yxMessageTop',yxMessageTop:{operation:9}},{lastOpt:'yxAllowAt'},{lastOpt:'yxAllowAt',yxAllowAt:'future'},{lastOpt:'yxAllowTop'},{lastOpt:'yxAllowTop',yxAllowTop:''}]
 for(const ext of invalid)assert.match(text(msg(3,{updatedTeamInfo:{serverExtension:JSON.stringify(ext)}})),/updated the group/)
 assert.match(text(msg(3,{updatedTeamInfo:{serverExtension:JSON.stringify({lastOpt:'yxMessageTop',yxMessageTop:{operation:1}})}})),/unpinned/)
 assert.match(text(msg(3,{updatedTeamInfo:{serverExtension:JSON.stringify({lastOpt:'yxAllowAt',yxAllowAt:'manager'})}})),/administrators/)
})
test('blank target IDs are rejected before resolving a generic member display name',()=>{
 for(const type of [1,6,7,8,10,402,406,407,408,409])assert.match(text(msg(type,{targetIds:['','  ']})),/updated the group/)
 assert.match(text(msg(0,{targetIds:['','b']})),/Alice.*Bob/)
 assert.ok(!text(msg(0,{targetIds:['','b']})).includes('Member'))
})
