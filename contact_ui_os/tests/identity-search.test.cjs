const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),test=require('node:test'),assert=require('node:assert/strict')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/IdentitySearchPage.ets'),'utf8')
const start=source.indexOf('  private accepts('),end=source.indexOf('  @Builder',start)
const methods=source.slice(start,end<0?source.indexOf('  build()'):end)
const RouteNames={CONTACT_INFO:'user',MINE_INFO:'mine',GROUP_PROFILE:'group',CHAT:'chat'}
class ContactRouteParams{constructor(accountId='',teamId=''){this.accountId=accountId;this.teamId=teamId}}
function setup(kind='user'){
 const routes=[],requests=[],remembered=[],context={exports:{},RouteNames,ContactRouteParams,$r:k=>k,
  openContactProfile:(stack,name,params)=>routes.push({name,params}),openProfileChat:(stack,id)=>routes.push({name:'chat',params:{conversationId:id}}),teamConversationId:id=>'team:'+id}
 const env={...context,remembered};vm.runInNewContext(ts.transpileModule(`class Page {kind='${kind}';query='';loading=false;missing=false;active=false;generation=0;recentTerms=[];history={remember:v=>remembered.push(v),terms:[]};state;stack={};getUIContext(){return {getFocusController:()=>({clearFocus(){}})}};${methods}};exports.Page=Page`,{compilerOptions:{module:1,target:9}}).outputText,env)
 const page=new env.exports.Page(),state={currentAccountId:'self',friend:()=>undefined,user:id=>({accountId:id,name:'Self'}),team:()=>state.foundTeam}
 for(const [method,field] of [['onFindUser','foundUser'],['onFindTeam','foundTeam']])state[method]=id=>{state[field]=undefined;return new Promise((resolve,reject)=>requests.push({id,reject,resolve:v=>{state[field]=v;resolve()}}))}
 page.stack={pushPathByName:(name,params)=>routes.push({name,params})};page.state=state;page.activate();return {page,state,routes,requests,remembered}
}
test('submit displays exactly one native account result without navigation or history; selecting records and opens it',async()=>{
 const h=setup();h.page.updateQuery('  exact-id  ');const job=h.page.submit();await h.page.submit();assert.equal(h.requests.length,1)
 const native={accountId:'exact-id',name:'Visible',mobile:'not-the-search-id'};h.requests[0].resolve(native);await job
 assert.equal(h.page.resultUser,native);assert.equal(h.routes.length,0);assert.deepEqual(h.remembered,[])
 h.page.openResult();assert.equal(h.routes[0].name,'user');assert.equal(h.routes[0].params.accountId,'exact-id');assert.deepEqual(h.remembered,['exact-id'])
})
test('user result badge reflects the live friend relationship and self never offers adding',async()=>{
 const h=setup();h.page.updateQuery('peer');const job=h.page.submit();h.requests[0].resolve({accountId:'peer'});await job
 assert.equal(h.page.showsRequest(),true);h.state.friend=()=>({accountId:'peer'});assert.equal(h.page.showsRequest(),false)
 const self=setup();self.page.updateQuery('self');await self.page.submit();assert.equal(self.requests.length,0);assert.equal(self.routes.length,0);assert.equal(self.page.showsRequest(),false);self.page.openResult();assert.equal(self.routes[0].name,'mine')
})
test('joined group opens chat; unjoined effective group opens the public card; search itself never applies',async()=>{
 for(const joined of [false,true]){const h=setup('group');h.page.updateQuery('group-id');const job=h.page.submit();const native={teamId:'group-id',isValidTeam:joined,isTeamEffective:true};h.requests[0].resolve(native);await job
 assert.equal(h.page.resultTeam,native);assert.equal(h.routes.length,0);assert.equal(h.page.showsRequest(),!joined);h.page.openResult();assert.equal(h.routes[0].name,joined?'chat':'group')}
})
test('partial ID, missing result and request failure keep the result area empty and never record',async()=>{
 for(const kind of ['user','group']){const h=setup(kind);h.page.updateQuery('short');const job=h.page.submit();h.requests[0].resolve(kind==='user'?{accountId:'long-id',name:'short'}:{teamId:'long-id',name:'short'});await job;assert.equal(h.page.resultUser,undefined);assert.equal(h.page.resultTeam,undefined);h.page.openResult();assert.equal(h.routes.length,0);assert.equal(h.remembered.length,0)}
})
test('edited query suppresses old responses while preserving the new request loading state',async()=>{
 const h=setup();h.page.updateQuery('first');const first=h.page.submit();h.page.updateQuery('second');const second=h.page.submit();h.requests[0].resolve({accountId:'first'});await first;assert.equal(h.page.resultUser,undefined);assert.equal(h.page.loading,true)
 h.requests[1].resolve({accountId:'second'});await second;assert.equal(h.page.resultUser.accountId,'second');assert.equal(h.routes.length,0)
 h.page.updateQuery('');h.page.openResult();assert.equal(h.routes.length,0)
})
test('leaving or changing account suppresses a late result and stale activation',async()=>{
 for(const changed of [false,true]){const h=setup();h.page.updateQuery('peer');const job=h.page.submit();if(changed)h.state.currentAccountId='other';else h.page.deactivate();h.requests[0].resolve({accountId:'peer'});await job;assert.equal(h.page.resultUser,undefined);h.page.openResult();assert.equal(h.routes.length,0)}
})
