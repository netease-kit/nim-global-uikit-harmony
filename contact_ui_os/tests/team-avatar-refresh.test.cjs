const test = require('node:test'), assert = require('node:assert/strict')
const { harness, deferred, settle } = require('./state-harness.cjs')
test('an avatar save waits for the new native team object before reporting success without an SDK event', async () => {
  const h = harness(), state = new h.ContactState(), read = deferred()
  state.attach(); await settle()
  state.teams = [{ teamId: 'g', teamType: 1, isValidTeam: true, avatar: 'old', updateInfoMode: 1 }]
  state.members = [{ teamId: 'g', accountId: 'self', inTeam: true, memberRole: 1 }]
  h.sdk.teamService.updateTeamInfo = async () => {}
  h.sdk.teamService.getTeamInfo = () => read.promise
  let finished = false
  const job = state.onUpdateTeam('g', { avatar: 'new' }).then(value => { finished = true; return value })
  await settle(); assert.equal(finished, false, 'avatar panel must stay pending until native read-back')
  const native = { teamId: 'g', teamType: 1, isValidTeam: true, avatar: 'new' }
  read.resolve(native); assert.equal(await job, true); assert.equal(state.team('g'), native)
})
test('an ordinary member cannot update the group avatar even when group info is editable by all members', async () => {
  const h = harness(), state = new h.ContactState()
  state.attach(); await settle()
  state.teams = [{ teamId: 'g', teamType: 1, isValidTeam: true, avatar: 'old', updateInfoMode: 1 }]
  state.members = [{ teamId: 'g', accountId: 'self', inTeam: true, memberRole: 0 }]
  let called = false
  h.sdk.teamService.updateTeamInfo = async () => { called = true }
  assert.equal(state.manages('g'), false)
  assert.equal(state.edits('g'), true)
  assert.equal(await state.onUpdateTeam('g', { avatar: 'new' }), false)
  assert.equal(called, false)
})
