const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
test('notification entry consumes pending IDs then delegates to the unique chat destination',()=>{
 const src=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/Index.ets'),'utf8')
 const a=src.indexOf('  onSessionReady()'),b=src.indexOf("  @Monitor('login.kicked')",a)
 const calls=[]
 const c={exports:{},console:{info(){}},getContext:()=>({}),ConversationMentions:{shared:{attach(){},detach(){}}},ContactState:{shared:{attach(){}}},ChatRouteParams:class{},RouteNames:{CHAT:'chat',LOGIN_INDEX:'OsLoginIndex',SMS_LOGIN:'OsSmsLogin'},openChatDestination:(stack,id,anchor)=>calls.push([stack,id,anchor])}
 vm.runInNewContext(ts.transpileModule('class Page{'+src.slice(a,b)+'};exports.Page=Page',{compilerOptions:{target:9,module:1}}).outputText,c)
 const p=new c.exports.Page();Object.assign(p,{session:{ready:true,accountId:'self'},conversations:{attach(){}},application:{pendingAccountId:'self',pendingConversationId:'conversation'},pathStack:{getAllPathName:()=>[]},tabsController:{changeIndex:i=>calls.push(i)}})
 p.onSessionReady();assert.equal(p.application.pendingConversationId,'');assert.equal(calls[0],0);assert.deepEqual(calls[1],[p.pathStack,'conversation',''])
 p.onSessionReady();assert.equal(calls.length,2)
 p.application={pendingAccountId:'other',pendingConversationId:'other-chat'};p.onSessionReady();assert.equal(calls.length,2);assert.equal(p.application.pendingConversationId,'')
})
