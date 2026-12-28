const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')
const { harness, settle } = require('./state-harness.cjs')

test('group join request can be sent again after a pending application', async () => {
  const h = harness(), state = new h.ContactState()
  state.attach()
  await settle()
  state.teams = [{ teamId: 'g', teamType: 1, isValidTeam: false, isTeamEffective: true, joinMode: 1, inviteMode: 0 }]
  let calls = 0
  h.sdk.teamService.applyJoinTeam = async (teamId) => {
    calls++
    return { teamId, teamType: 1, isValidTeam: false, isTeamEffective: false, joinMode: 1, inviteMode: 0 }
  }
  assert.equal(await state.onJoinTeam('g', 'first'), true)
  assert.equal(state.busy, false)
  assert.equal(state.team('g')?.isTeamEffective, true, 'pending application must not wipe the public group state')
  assert.equal(await state.onJoinTeam('g', 'second'), true)
  assert.equal(calls, 2)
  const page = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
  const button = page.slice(page.indexOf("if (this.kind === 'profile') {\n            Row() {"), page.indexOf("}.width('100%').padding({ start: LengthMetrics.vp(20), end: LengthMetrics.vp(20), top: LengthMetrics.vp(12), bottom: LengthMetrics.vp(16) })", page.indexOf("if (this.kind === 'profile') {\n            Row() {")))
  assert.ok(button.length > 0)
  assert.match(button, /buttonEnabled: !this\.state\.busy && !!this\.state\.team\(this\.teamId\) &&/)
  assert.doesNotMatch(button, /isTeamEffective/)
})
