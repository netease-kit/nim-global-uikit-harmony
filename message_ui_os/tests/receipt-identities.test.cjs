const test=require('node:test'),assert=require('node:assert/strict')
const {harness,message}=require('./state-harness.cjs')
test('receipt participants use current native friend/member/user references and profile events refresh them',async()=>{
 const {state,sdk,MessageModel}=harness(),s=state.session('team:g');s.isGroup=true
 const user={accountId:'peer',name:'Nickname',avatar:'avatar'},friend={accountId:'peer',alias:'Alias'},member={accountId:'peer',teamId:'g',teamNick:'Group nickname'}
 sdk.messageService.getTeamMessageReceiptDetail=async()=>({readReceipt:{readCount:1,unreadCount:0},readAccountList:['peer'],unreadAccountList:[]})
 sdk.userService.getUserList=async()=>[user];sdk.friendService.getFriendByIds=async()=>[friend];sdk.teamService.getTeamMemberListByIds=async()=>[member]
 await state.readReceipts(s,new MessageModel(message({conversationId:'team:g'})))
 assert.equal(s.receiptFailed,false);assert.equal(s.receiptUsers[0],user)
 assert.equal(s.receiptMembers?.[0],member,'group nickname must be available alongside the receipt user')
 assert.equal(state.friends.find(f=>f.accountId==='peer'),friend)
 const newer={accountId:'peer',name:'Updated',avatar:'new-avatar'}
 sdk.userService.emit('onUserProfileChanged',[newer]);assert.equal(s.receiptUsers[0],newer)
 const changed={...member,teamNick:'Updated group nickname'}
 sdk.teamService.emit('onTeamMemberInfoUpdated',[changed]);assert.equal(s.receiptMembers[0],changed)
})
test('receipt counts and account IDs display before slow identity lookups and remain usable when profiles fail',async()=>{
 const {state,sdk,MessageModel}=harness(),s=state.session('team:g');s.isGroup=true
 const detail={readReceipt:{readCount:1,unreadCount:0},readAccountList:['peer'],unreadAccountList:[]}
 sdk.messageService.getTeamMessageReceiptDetail=async()=>detail
 let rejectProfile;sdk.userService.getUserList=()=>new Promise((_,reject)=>rejectProfile=reject)
 sdk.friendService.getFriendByIds=async()=>[];sdk.teamService.getTeamMemberListByIds=async()=>[]
 const loading=state.readReceipts(s,new MessageModel(message({conversationId:'team:g'})))
 while(!rejectProfile)await new Promise(resolve=>setImmediate(resolve))
 assert.equal(s.receiptDetail,detail);assert.equal(s.receiptLoading,false,'identity queries must not hold the receipt list spinner')
 rejectProfile(Error('profile temporarily unavailable'));await loading
 assert.equal(s.receiptFailed,false,'profile metadata failure must not hide a successful receipt query')
 assert.equal(s.receiptDetail,detail)
})
