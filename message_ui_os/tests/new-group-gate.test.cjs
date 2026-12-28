const test=require('node:test'),assert=require('node:assert/strict')
const {harness}=require('./state-harness.cjs')
function deferred(){let resolve;const promise=new Promise(r=>resolve=r);return {promise,resolve}}
function setup(){
 const h=harness(),s=h.state.session('team:new');s.isGroup=true
 const team={teamId:'new',teamType:1,memberCount:2,isValidTeam:true,chatBannedMode:0}
 const mine={teamId:'new',accountId:'me',inTeam:true,memberRole:1,chatBanned:false}
 h.sdk.teamService.getTeamInfo=async()=>team;h.sdk.teamService.getTeamMemberListByIds=async()=>[mine]
 return {...h,s,team,mine}
}
test('a joined peer arriving during initial member query does not leave a new group disabled',async()=>{
 const h=setup(),read=deferred();h.sdk.teamService.getTeamMemberListByIds=()=>read.promise
 const job=h.state.refreshGate(h.s);await Promise.resolve()
 h.sdk.teamService.emit('onTeamMemberJoined',[{teamId:'new',accountId:'peer',inTeam:true}]);read.resolve([h.mine]);await job
 assert.equal(h.s.inputAllowed,true);assert.equal(h.s.mineMember,h.mine)
})
test('a fresh team event during initial member query still allows the owner to chat',async()=>{
 const h=setup(),read=deferred();h.sdk.teamService.getTeamMemberListByIds=()=>read.promise
 const job=h.state.refreshGate(h.s);await Promise.resolve();const latest={...h.team,memberCount:3}
 h.sdk.teamService.emit('onTeamInfoUpdated',latest);read.resolve([h.mine]);await job
 assert.equal(h.s.inputAllowed,true);assert.equal(h.s.team,latest)
})
test('a new own-member snapshot arriving before team info is applied is retained and re-evaluated',async()=>{
 const h=setup(),read=deferred();h.sdk.teamService.getTeamInfo=()=>read.promise
 const job=h.state.refreshGate(h.s);h.sdk.teamService.emit('onTeamMemberInfoUpdated',[h.mine]);read.resolve(h.team);await job
 assert.equal(h.s.inputAllowed,true);assert.equal(h.s.mineMember,h.mine)
})
test('an own-member removal during initial query cannot be undone by a stale member response',async()=>{
 const h=setup(),read=deferred();h.sdk.teamService.getTeamMemberListByIds=()=>read.promise
 const job=h.state.refreshGate(h.s);await Promise.resolve();h.sdk.teamService.emit('onTeamMemberLeft',[h.mine]);read.resolve([h.mine]);await job
 assert.equal(h.s.inputAllowed,false);assert.equal(h.s.mineMember,undefined)
})
test('an updated mute/invalid team cannot be overwritten by a pending older team read',async()=>{
 for(const invalid of [false,true]){const h=setup(),read=deferred();h.sdk.teamService.getTeamInfo=()=>read.promise
 const job=h.state.refreshGate(h.s);const latest={...h.team,chatBannedMode:invalid?0:3,isValidTeam:!invalid}
 h.sdk.teamService.emit('onTeamInfoUpdated',latest);read.resolve(h.team);await job
 assert.equal(h.s.team,latest);assert.equal(h.s.inputAllowed,false)}
})
test('a real own-member mute event wins over an earlier unmuted member query',async()=>{
 const h=setup(),read=deferred();h.sdk.teamService.getTeamMemberListByIds=()=>read.promise
 const job=h.state.refreshGate(h.s);await Promise.resolve();const muted={...h.mine,chatBanned:true}
 h.sdk.teamService.emit('onTeamMemberInfoUpdated',[muted]);read.resolve([h.mine]);await job
 assert.equal(h.s.mineMember,muted);assert.equal(h.s.inputAllowed,false)
})
