const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function load(){
 const file=path.join(__dirname,'../src/main/ets/config/OsTeamKind.ets');assert.ok(fs.existsSync(file),'shared native team classifier must exist')
 const ctx={exports:{},require:()=>({V2NIMTeamType:{V2NIM_TEAM_TYPE_NORMAL:1}})}
 vm.runInNewContext(ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:1,target:9}}).outputText,ctx);return ctx.exports
}
test('discussion and advanced groups use NORMAL; only a true discussion extension marks a discussion',()=>{
 const p=load();assert.equal(p.osIsDiscussionTeam({teamType:1,serverExtension:'{"im_ui_kit_group":true}'}),true)
 for(const ext of [undefined,'','{}','{"im_ui_kit_group":false}','{"im_ui_kit_group":"true"}','{"other":"im_ui_kit_group"}','null','broken'])assert.equal(p.osIsDiscussionTeam({teamType:1,serverExtension:ext}),false,ext)
 assert.equal(p.osIsDiscussionTeam({teamType:1,serverExtension:'im_ui_kit_group'}),true)
 for(const teamType of [0,2])assert.equal(p.osIsDiscussionTeam({teamType,serverExtension:'{"im_ui_kit_group":true}'}),false)
 assert.equal(p.osIsDiscussionTeam(undefined),false)
})
test('my-group projection excludes invalid/left and super groups and filters by category and query',()=>{
 const p=load(),teams=[{teamId:'d',teamType:1,isValidTeam:true,name:'Alpha',serverExtension:'{"im_ui_kit_group":true}'},{teamId:'a',teamType:1,isValidTeam:true,name:'Beta'},{teamId:'s',teamType:2,isValidTeam:true,name:'Alpha'},{teamId:'gone',teamType:1,isValidTeam:false,name:'Alpha'}]
 assert.deepEqual(Array.from(p.osJoinedTeams(teams,true,''),t=>t.teamId),['d'])
 assert.deepEqual(Array.from(p.osJoinedTeams(teams,false,''),t=>t.teamId),['a'])
 assert.equal(p.osJoinedTeams(teams,true,'beta').length,0);assert.equal(p.osJoinedTeams(teams,true,'ALP').length,1)
})
