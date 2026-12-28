const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const roles = { V2NIM_TEAM_MEMBER_ROLE_OWNER: 1, V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2, V2NIM_TEAM_MEMBER_ROLE_NORMAL: 0 }
function page(members) {
 const source = fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/TeamPages.ets'),'utf8')
 const start=source.indexOf('  refreshLists(): void {'), end=source.indexOf('\n  private listsPage()',start)
 const sorting=path.join(__dirname,'../src/main/ets/view/TeamMemberOrder.ets'), c={exports:{},require:()=>({V2NIMTeamMemberRole:roles})}
 if(fs.existsSync(sorting))vm.runInNewContext(ts.transpileModule(fs.readFileSync(sorting,'utf8'),{compilerOptions:{target:9,module:1}}).outputText,c)
 const context={exports:{},V2NIMTeamMemberRole:roles,osJoinedTeams:()=>[],compareTeamMembers:c.exports.compareTeamMembers}
 vm.runInNewContext(ts.transpileModule(`class Page {${source.slice(start,end)}}; exports.Page=Page`,{compilerOptions:{target:9,module:1}}).outputText,context)
 const p=new context.exports.Page();p.ui={language:'en'};p.indexLanguage='en';p.indexStrategy={project:items=>({rows:items.slice().sort((a,b)=>a.accountId.localeCompare(b.accountId)).map(item=>({item,section:'A',startsSection:true}))})}
 p.kind='members';p.teamId='g';p.listsPage=()=>true;p.personSearch=()=>({matches:true});p.state={members,currentAccountId:'self',member:()=>undefined,sortedFriends:()=>[],teams:[],name:id=>id}
 p.friends={replace(){}};p.groups={replace(){}};p.members={replace(rows){this.rows=rows}};return p
}
test('member list orders owner, admins and members by native joinTime, without alphabetical grouping or SDK copies',()=>{
 const input=[['a',0,80],['zOwner',1,100],['zAdmin',2,90],['bAdmin',2,20],['zMember',0,10]].map(([accountId,memberRole,joinTime])=>({accountId,memberRole,joinTime,teamId:'g',inTeam:true}))
 const p=page(input);p.refreshLists();const rows=p.members.rows.map(row=>row.item??row)
 assert.deepEqual(Array.from(rows,m=>m.accountId),['zOwner','bAdmin','zAdmin','zMember','a'])
 assert.ok(rows.every(row=>input.includes(row)));assert.ok(p.members.rows.every(row=>!row.startsSection))
 assert.deepEqual(input.map(m=>m.accountId),['a','zOwner','zAdmin','bAdmin','zMember'])
})
test('search filters membership before native-role sorting, and ties retain SDK order',()=>{
 const input=[{accountId:'first',memberRole:0,joinTime:1,teamId:'g',inTeam:true},{accountId:'second',memberRole:0,joinTime:1,teamId:'g',inTeam:true},{accountId:'outside',memberRole:1,joinTime:0,teamId:'other',inTeam:true},{accountId:'left',memberRole:1,joinTime:0,teamId:'g',inTeam:false}]
 const p=page(input);p.personSearch=id=>({matches:id!=='second'});p.refreshLists();assert.deepEqual(Array.from(p.members.rows,row=>(row.item??row).accountId),['first'])
 p.personSearch=()=>({matches:true});p.refreshLists();assert.deepEqual(Array.from(p.members.rows,row=>(row.item??row).accountId),['first','second'])
})
