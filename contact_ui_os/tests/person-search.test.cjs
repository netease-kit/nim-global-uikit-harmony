const test = require('node:test'), assert = require('node:assert/strict')
const { harness } = require('./state-harness.cjs')
test('联系人过滤包含被备注隐藏的用户昵称并保留原始SDK引用', () => {
  const { ContactState } = harness(), state = ContactState.shared
  const friend = Object.freeze({ accountId: 'peer123', alias: 'Work', userProfile: { name: 'Profile Name' } })
  state.friends = [friend]
  assert.equal(state.sortedFriends('PROFILE')[0], friend)
  assert.equal(state.sortedFriends('peer')[0], friend)
  state.users = [{ accountId: 'peer123', name: 'Fresh Name' }]
  assert.equal(state.sortedFriends('fresh')[0], friend)
  assert.equal(state.sortedFriends('profile').length, 0, '旧资料快照不覆盖最新原生用户资料')
  assert.equal(state.sortedFriends('.*').length, 0)
})
