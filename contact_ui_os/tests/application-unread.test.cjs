const test=require('node:test'),assert=require('node:assert/strict');const {harness,settle,deferred}=require('./state-harness.cjs')
test('background verification refresh preserves unread; visiting the verification page marks both kinds read',async()=>{const h=harness(),s=new h.ContactState(),calls=[];h.sdk.friendService.setAddApplicationRead=async()=>calls.push('friend');h.sdk.teamService.setTeamJoinActionInfoRead=async()=>calls.push('team');s.attach();await settle();h.sdk.friendService.getAddApplicationUnreadCount=async()=>2;h.sdk.teamService.getTeamJoinActionInfoUnreadCount=async()=>3;await s.onLoadApplications();assert.deepEqual(calls,[]);assert.equal(s.applicationUnreadCount,5);assert.equal(s.friendApplicationUnreadCount,2);await s.onLoadApplications(true);assert.deepEqual(calls,['friend','team']);assert.equal(s.applicationUnreadCount,0);assert.equal(s.friendApplicationUnreadCount,0)})
test('old account unread reads cannot populate the next session badge',async()=>{const h=harness(),s=new h.ContactState();s.attach();await settle();const d=deferred();h.sdk.friendService.getAddApplicationUnreadCount=()=>d.promise;h.sdk.teamService.getTeamJoinActionInfoUnreadCount=async()=>4;const job=s.onLoadApplicationUnread();s.detach();h.setAccount('next');d.resolve(9);await job;assert.equal(s.applicationUnreadCount,0);assert.equal(s.friendApplicationUnreadCount,0)})
test('processed friend requests stay visible in the list after being handled',async()=>{
  const h=harness(),s=new h.ContactState();s.attach();await settle();
  const pending={applicantAccountId:'a',recipientAccountId:'self',status:0,timestamp:1};
  const accepted={applicantAccountId:'b',recipientAccountId:'self',status:1,timestamp:2};
  const outgoing={applicantAccountId:'self',recipientAccountId:'c',status:0,timestamp:3};
  const infos=[pending,accepted,outgoing];
  h.sdk.friendService.getAddApplicationList=async()=>({infos,finished:true,offset:0});
  await s.onLoadApplications();
  assert.deepEqual(Array.from(s.friendApplications,x=>x.applicantAccountId),['a','b','self']);
  h.sdk.friendService.acceptAddApplication=async application=>{application.status=1};
  assert.equal(await s.onFriendApplication(s.friendApplications[0],true),true);
  await settle();
  assert.equal(s.friendApplications.length,3,'accepted and historical requests stay visible');
  assert.equal(s.friendApplications[0].status,1);
})
test('friend-added event refreshes an application that was accepted before the local status update completed',async()=>{
  const h=harness(),s=new h.ContactState();s.attach();await settle();
  let status=0;
  const application=()=>({applicantAccountId:'a',recipientAccountId:'self',status,timestamp:1});
  h.sdk.friendService.getAddApplicationList=async()=>({infos:[application()],finished:true,offset:0});
  await s.onLoadApplications();
  h.sdk.friendService.acceptAddApplication=async()=>{};
  assert.equal(await s.onFriendApplication(application(),true),true);
  await settle();
  assert.equal(s.friendApplications[0].status,0,'immediate reload still sees the pre-update SDK status');
  status=1;
  h.sdk.friendService.emit('onFriendAdded',{accountId:'a'});
  await settle();
  assert.equal(s.friendApplications[0].status,1,'friend-added event reloads the accepted application');
})
