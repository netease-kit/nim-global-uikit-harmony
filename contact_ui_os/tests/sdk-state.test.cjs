const test = require('node:test')
const assert = require('node:assert/strict')
const { harness, deferred, settle } = require('./state-harness.cjs')
async function active() {
  const env = harness()
  const state = new env.ContactState()
  state.attach()
  await settle()
  env.toasts.length = 0
  return { ...env, state }
}
function roles(state, ownRole = 1) {
  state.teams = [{ teamId: 'g', teamType: 1, isValidTeam: true, isTeamEffective: true, joinMode: 1, inviteMode: 0, updateInfoMode: 0 }]
  state.members = [
    { teamId: 'g', accountId: 'self', memberRole: ownRole, inTeam: true },
    { teamId: 'g', accountId: 'peer', memberRole: 0, inTeam: true },
    { teamId: 'g', accountId: 'manager', memberRole: 2, inTeam: true }
  ]
}
test('attach is idempotent; every listener is removed; account switch clears all native state', async () => {
  const { sdk, state, setAccount } = await active()
  const services = ['friendService', 'userService', 'teamService', 'subscriptionService', 'loginService']
  const counts = services.map(name => sdk[name].listenerCount())
  assert.ok(counts.every(count => count > 0))
  state.attach()
  assert.deepEqual(services.map(name => sdk[name].listenerCount()), counts)
  state.users = [{ accountId: 'old', name: 'Private' }]
  state.pendingTeamAvatar = 'private-url'
  setAccount('new-account')
  state.attach()
  assert.equal(state.currentAccountId, 'new-account')
  assert.equal(state.users.some(user => user.accountId === 'old'), false)
  assert.equal(state.pendingTeamAvatar, '')
  state.detach()
  assert.deepEqual(services.map(name => sdk[name].listenerCount()), [0, 0, 0, 0, 0])
  assert.equal(state.currentAccountId, '')
})
test('older contact query and old-account completion cannot overwrite latest native results', async () => {
  const { sdk, state, setAccount } = await active()
  const old = deferred(), latest = deferred()
  let calls = 0
  sdk.friendService.getFriendList = () => (++calls === 1 ? old.promise : latest.promise)
  const first = state.onLoadContacts(), second = state.onLoadContacts()
  const friend = { accountId: 'latest' }
  latest.resolve([friend])
  await second
  old.resolve([{ accountId: 'stale' }])
  await first
  assert.equal(state.friends[0], friend)
  const accountRequest = deferred()
  sdk.friendService.getFriendList = () => accountRequest.promise
  const pending = state.onLoadContacts()
  setAccount('another-account')
  state.detach()
  accountRequest.resolve([{ accountId: 'private-old-account' }])
  await pending
  assert.equal(state.friends.length, 0)
  assert.equal(state.loading, false)
})
test('friend deletion callback changes relationship in place while preserving native user profile', async () => {
  const { sdk, state } = await active()
  const user = { accountId: 'peer', name: 'Alice' }
  state.friends = [{ accountId: 'peer', alias: 'Remark', userProfile: user }]
  sdk.friendService.emit('onFriendDeleted', 'peer', 1)
  assert.equal(state.friend('peer'), undefined)
  assert.equal(state.user('peer'), user)
  assert.equal(state.name('peer'), 'Alice')
})
test('friend request always uses APPLY with empty postscript and failure never reports success', async () => {
  const { sdk, state, toasts } = await active()
  let parameters
  sdk.friendService.addFriend = async (id, params) => { parameters = { id, params } }
  assert.equal(await state.onApplyFriend('peer'), true)
  assert.equal(parameters.id, 'peer')
  assert.equal(parameters.params.addMode, 2)
  assert.equal(parameters.params.postscript, '')
  toasts.length = 0
  sdk.friendService.addFriend = async () => { throw Error('network failure') }
  assert.equal(await state.onApplyFriend('peer'), false)
  assert.equal(state.busy, false)
  assert.equal(state.friend('peer'), undefined)
  assert.deepEqual(toasts.map(toast => toast.key), ['app.string.os_operation_failed'])
})
test('live member role demotion prevents administrator promotion, peer mute and owner transfer', async () => {
  const { sdk, state } = await active()
  roles(state, 1)
  let promotions = 0
  sdk.teamService.updateTeamMemberRole = async () => { promotions++ }
  sdk.teamService.getTeamMemberListByIds = async () => []
  sdk.teamService.getTeamMemberList = async () => ({ memberList: [], finished: true, nextToken: '' })
  sdk.teamService.emit('onTeamMemberInfoUpdated', [{ teamId: 'g', accountId: 'self', memberRole: 2, inTeam: true }])
  assert.equal(await state.onSetManager('g', 'peer', true), false)
  assert.equal(await state.onMuteMember('g', 'manager', true), false)
  assert.equal(await state.onTransferTeam('g', 'peer'), false)
  assert.equal(promotions, 0)
})
test('shared content scans more than 101 pages iteratively, deduplicates native messages, and reports only final totals', async () => {
  const { sdk, state } = await active()
  let calls = 0
  const messages = Array.from({ length: 125 }, (_, index) => ({ messageClientId: `m${index}`, messageType: index % 3 === 0 ? 1 : index % 3 === 1 ? 3 : 6 }))
  sdk.messageService.searchLocalMessages = async params => {
    const index = calls++
    assert.equal(params.limit, 100)
    assert.equal(params.pageToken, index === 0 ? '' : String(index))
    assert.equal(state.sharedCount('p2p:peer', 1), undefined)
    return { items: [{ conversationId: 'p2p:peer', messages: index === 0 ? [messages[index]] : [messages[index - 1], messages[index]] }], hasMore: index < 124, nextPageToken: String(index + 1) }
  }
  await state.loadSharedContent('p2p:peer', 'peer')
  assert.equal(calls, 125)
  assert.equal(state.sharedMessages.get('p2p:peer').length, 125)
  assert.equal(state.sharedMessages.get('p2p:peer')[0], messages[0])
  assert.equal(state.sharedCount('p2p:peer', 1), 42)
  assert.equal(state.sharedCount('p2p:peer', 3), 42)
  assert.equal(state.sharedCount('p2p:peer', 6), 41)
  assert.equal(state.sharedContentAccountIds.includes('peer'), true)
})
test('a broken shared cursor exposes failure without publishing partial totals or fake zero', async () => {
  const { sdk, state } = await active()
  sdk.messageService.searchLocalMessages = async () => ({ items: [], hasMore: true, nextPageToken: '' })
  await state.loadSharedContent('p2p:peer')
  assert.equal(state.sharedCount('p2p:peer', 1), undefined)
  assert.equal(state.sharedFailed.has('p2p:peer'), true)
  assert.equal(state.sharedLoading.has('p2p:peer'), false)
})
test('self profile update forwards mobile, email, birthday and gender to the native user service', async () => {
  const { sdk, state } = await active()
  let sent
  sdk.userService.updateSelfUserProfile = async params => { sent = params }
  assert.equal(await state.onUpdateUser({ name: 'New', sign: 'S', mobile: '13800000000', email: 'a@b.c', birthday: '2000-1-2', gender: 2 }), true)
  assert.deepEqual(JSON.parse(JSON.stringify(sent)), { name: 'New', sign: 'S', mobile: '13800000000', email: 'a@b.c', birthday: '2000-1-2', gender: 2 })
})
test('avatar picker selects one image, uploads its copied cache file, then updates native user', async () => {
  const { sdk, state, picker, fileIo } = await active()
  const order = []
  picker.uris = ['photo://one']
  fileIo.copyFile = async () => order.push('copy')
  sdk.storageService.createUploadFileTask = params => { order.push('task'); assert.equal(params.sceneName, 'nim_default_profile_icon'); return { uploadParams: params } }
  sdk.storageService.uploadFile = async () => { order.push('upload'); return 'https://native-avatar' }
  sdk.userService.updateSelfUserProfile = async params => { order.push('update'); assert.equal(params.avatar, 'https://native-avatar') }
  assert.equal(await state.onPickUserAvatar({ cacheDir: '/cache' }), true)
  assert.deepEqual(order, ['copy', 'task', 'upload', 'update'])
  assert.equal(state.user('self'), undefined, 'UI waits for native profile data instead of fabricating a user')
})
test('cancelling a new group flow invalidates a picker upload that completes late', async () => {
  const { sdk, state, picker } = await active()
  const upload = deferred()
  picker.uris = ['photo://one']
  sdk.storageService.createUploadFileTask = () => ({})
  sdk.storageService.uploadFile = () => upload.promise
  const pending = state.onPickTeamAvatar('', { cacheDir: '/cache' })
  await settle()
  state.resetCreateTeamDraft()
  upload.resolve('https://avatar-from-old-flow')
  assert.equal(await pending, false)
  assert.equal(state.pendingTeamAvatar, '')
})

test('pending member role query cannot overwrite a newer demotion callback', async () => {
  const { sdk, state } = await active()
  roles(state, 1)
  const firstPage = deferred()
  let memberQueries = 0
  sdk.teamService.getTeamMemberListByIds = async () => [state.member('g', 'self')]
  sdk.teamService.getTeamMemberList = async () => {
    if (++memberQueries === 1) return firstPage.promise
    return { memberList: [{ teamId: 'g', accountId: 'self', memberRole: 0, inTeam: true }], finished: true }
  }
  const pending = state.onLoadMembers('g')
  await settle()
  sdk.teamService.emit('onTeamMemberInfoUpdated', [{ teamId: 'g', accountId: 'self', memberRole: 0, inTeam: true }])
  await settle()
  firstPage.resolve({ memberList: [{ teamId: 'g', accountId: 'self', memberRole: 1, inTeam: true }], finished: true })
  await pending
  assert.equal(state.owner('g'), false)
  assert.equal(state.member('g', 'self').memberRole, 0)
  assert.equal(state.loading, false)
})
test('team validation dispatches native invitations and applications separately with role checks', async () => {
  const { sdk, state } = await active()
  roles(state, 1)
  const calls = []
  sdk.teamService.acceptJoinApplication = async record => calls.push(['application', record])
  sdk.teamService.rejectInvitation = async record => calls.push(['invitation', record])
  const application = { teamId: 'g', teamType: 1, actionStatus: 0, actionType: 0, fromAccountId: 'peer' }
  const invitation = { teamId: 'g', teamType: 1, actionStatus: 0, actionType: 2, targetAccountId: 'self' }
  assert.equal(await state.onTeamApplication(application, true), true)
  assert.equal(calls[0][0], 'application')
  assert.equal(calls[0][1], application)
  assert.equal(await state.onTeamApplication(invitation, false), true)
  assert.equal(calls[1][0], 'invitation')
  invitation.targetAccountId = 'other-user'
  assert.equal(await state.onTeamApplication(invitation, false), false)
  assert.equal(calls.length, 2)
})
test('partial member invitation preserves only SDK failure IDs and never reports full success', async () => {
  const { sdk, state, toasts } = await active()
  roles(state, 1)
  sdk.teamService.inviteMember = async () => ['failed-peer']
  sdk.teamService.getTeamMemberListByIds = async () => [state.member('g', 'self')]
  sdk.teamService.getTeamMemberList = async () => ({ memberList: state.members, finished: true })
  assert.equal(await state.onInviteMembers('g', ['peer', 'failed-peer']), false)
  assert.deepEqual(Array.from(state.failedInviteeAccountIds), ['failed-peer'])
  assert.equal(toasts.filter(toast => toast.key === 'app.string.os_operation_succeeded').length, 0)
  assert.equal(toasts[0].key, 'app.string.os_members_failed')
})
test('native presence remains online on another client and ignores older status notifications', async () => {
  const { sdk, state } = await active()
  sdk.subscriptionService.emit('onUserStatusChanged', [
    { accountId: 'peer', clientType: 1, statusType: 1, publishTime: 20 },
    { accountId: 'peer', clientType: 2, statusType: 1, publishTime: 20 }
  ])
  sdk.subscriptionService.emit('onUserStatusChanged', [{ accountId: 'peer', clientType: 1, statusType: 2, publishTime: 30 }])
  assert.equal(state.onlineAccountIds.includes('peer'), true)
  sdk.subscriptionService.emit('onUserStatusChanged', [{ accountId: 'peer', clientType: 2, statusType: 2, publishTime: 30 }])
  assert.equal(state.onlineAccountIds.includes('peer'), false)
  sdk.subscriptionService.emit('onUserStatusChanged', [{ accountId: 'peer', clientType: 2, statusType: 1, publishTime: 10 }])
  assert.equal(state.onlineAccountIds.includes('peer'), false)
})
test('late cloud profile lookup cannot replace a newer native profile callback', async () => {
  const { sdk, state } = await active()
  const cloud = deferred()
  sdk.userService.getUserListFromCloud = () => cloud.promise
  const load = state.onLoadProfile('peer')
  const fresh = { accountId: 'peer', name: 'Fresh' }
  sdk.userService.emit('onUserProfileChanged', [fresh])
  cloud.resolve([{ accountId: 'peer', name: 'Old' }])
  await load
  assert.equal(state.user('peer'), fresh)
})

test('native advanced-group creation preserves existing free/no-auth defaults with restricted management', async () => {
  const { sdk, state } = await active()
  let submitted
  const team = { teamId: 'created', teamType: 1, name: 'Real team', isValidTeam: true }
  sdk.teamService.createTeam = async params => { submitted = params; return { team, failedList: [] } }
  sdk.teamService.getTeamMemberListByIds = async () => []
  sdk.teamService.getTeamMemberList = async () => ({ memberList: [], finished: true })
  const created = await state.onCreateTeam({ name: 'Real team', teamType: 1 }, ['peer'])
  assert.equal(created, team)
  assert.equal(state.team('created'), team)
  assert.equal(submitted.joinMode, 0)
  assert.equal(submitted.agreeMode, 1)
  assert.equal(submitted.inviteMode, 0)
  assert.equal(submitted.updateInfoMode, 0)
  assert.equal(submitted.updateExtensionMode, 0)
  assert.equal(submitted.serverExtension, undefined)
})
test('querying native profile subscribes status once, and detach unsubscribes only owned accounts', async () => {
  const { sdk, state } = await active()
  const subscriptions = [], removals = []
  sdk.subscriptionService.subscribeUserStatus = async params => { subscriptions.push(...params.accountIds); return [] }
  sdk.subscriptionService.unsubscribeUserStatus = async params => { removals.push(...params.accountIds); return [] }
  await state.onLoadProfile('peer')
  await state.onLoadProfile('peer')
  assert.deepEqual(subscriptions, ['peer'])
  state.detach()
  await settle()
  assert.deepEqual(removals, ['peer'])
})

test('a callback captured by a previous listener registration cannot leak peers into a new account', async () => {
  const { sdk, state, setAccount } = await active()
  const callback = [...sdk.friendService.listeners.get('onFriendAdded')][0]
  setAccount('new-account')
  state.attach()
  await settle()
  callback({ accountId: 'private-peer-from-old-account' })
  assert.equal(state.friends.length, 0)
})
