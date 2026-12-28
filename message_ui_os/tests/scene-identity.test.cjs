// 真实生产hydrate及异步好友事件的身份一致性回归。
const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { harness, message } = require(path.join(__dirname, 'state-harness.cjs'));

function mediaFixture(sdk) {
  sdk.userService.getUserList = async ids => ids.map(accountId => ({ accountId, name: 'Profile Name' }));
}

test('direct profile-to-media hydration must expose the same friend alias in content and caption', async () => {
  const { state, sdk, MessageModel } = harness();
  mediaFixture(sdk);
  sdk.friendService.getFriendByIds = async ids => ids.map(accountId => ({ accountId, alias: 'Local Alias' }));
  const session = state.session('p2p:peer');
  const model = new MessageModel(message({ messageType: 1 }));
  session.media = [model];
  await state.hydrate([model]);
  assert.equal(state.friends.find(friend => friend.accountId === 'peer').alias, 'Local Alias');
  assert.equal(session.media[0].senderName, 'Local Alias');
  // 修前为Profile Name；副标题必须由同一版本的SDK好友原引用同步。
  assert.equal(session.title, 'Local Alias');
});

test('a later friend event remains authoritative when an older media hydration query returns', async () => {
  const { state, sdk, MessageModel } = harness();
  mediaFixture(sdk);
  let finish;
  sdk.friendService.getFriendByIds = () => new Promise(resolve => { finish = resolve; });
  const session = state.session('p2p:peer');
  const model = new MessageModel(message({ messageType: 1 }));
  session.media = [model];
  const searching = state.hydrate([model]);
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(typeof finish, 'function');
  sdk.friendService.emit('onFriendInfoChanged', { accountId: 'peer', alias: 'Latest Alias' });
  finish([{ accountId: 'peer', alias: 'Old Alias' }]);
  await searching;
  assert.equal(session.title, 'Latest Alias');
  assert.equal(session.media[0].senderName, 'Latest Alias');
});

test('late forward friend snapshots cannot restore a deleted alias or replace a newer event', async () => {
 for(const action of ['delete','update']) {
  const {state,sdk}=harness();let release
  state.friends=[{accountId:'peer',alias:'Before'}]
  sdk.localConversationService.getConversationList=async()=>({conversationList:[],finished:true})
  sdk.friendService.getFriendList=()=>new Promise(resolve=>release=resolve)
  const loading=state.loadForwardTargets()
  if(action==='delete')sdk.friendService.emit('onFriendDeleted','peer')
  else sdk.friendService.emit('onFriendInfoChanged',{accountId:'peer',alias:'Latest'})
  release([{accountId:'peer',alias:'Old response'},{accountId:'other',alias:'Other'}]);await loading
  const current=state.friends.find(f=>f.accountId==='peer')
  assert.equal(current?.alias,action==='delete'?undefined:'Latest')
  assert.ok(state.friends.some(f=>f.accountId==='other'),'unaffected rows still load')
 }
})

test('a late SDK user lookup cannot restore the nickname or avatar replaced by a newer native event',async()=>{
 const {state,sdk,MessageModel}=harness();let release
 sdk.userService.getUserList=()=>new Promise(resolve=>release=resolve)
 const s=state.session('p2p:peer'),m=new MessageModel(message({messageType:1}));s.media=[m]
 const loading=state.hydrate([m]);while(!release)await new Promise(r=>setImmediate(r))
 sdk.userService.emit('onUserProfileChanged',[{accountId:'peer',name:'Latest name',avatar:'latest-avatar'}])
 release([{accountId:'peer',name:'Old name',avatar:'old-avatar'}]);await loading
 assert.equal(s.peer.name,'Latest name');assert.equal(m.senderName,'Latest name');assert.equal(m.senderAvatar,'latest-avatar')
})
