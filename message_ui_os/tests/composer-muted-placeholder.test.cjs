const test = require('node:test'), assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path')

test('only actually muted group members show the Muted composer placeholder', () => {
  const { harness } = require('./state-harness.cjs')
  const session = harness().state.session('group:team')
  session.isGroup = true
  session.team = { isValidTeam: true, chatBannedMode: 0 }
  session.mineMember = { inTeam: true, memberRole: 0, chatBanned: false }
  assert.equal(session.groupMuted, false)
  session.mineMember = { inTeam: true, memberRole: 0, chatBanned: true }
  assert.equal(session.groupMuted, true)
  session.mineMember = { inTeam: true, memberRole: 0, chatBanned: false }
  session.team = { isValidTeam: true, chatBannedMode: 1 }
  assert.equal(session.groupMuted, true)
  session.mineMember = { inTeam: true, memberRole: 1, chatBanned: false }
  assert.equal(session.groupMuted, false)
  session.team = { isValidTeam: true, chatBannedMode: 3 }
  assert.equal(session.groupMuted, true)
  session.team = { isValidTeam: false, chatBannedMode: 3 }
  assert.equal(session.groupMuted, false)
  session.isGroup = false
  session.team = { isValidTeam: true, chatBannedMode: 3 }
  assert.equal(session.groupMuted, false)
})

test('composer placeholder uses Muted for a muted group and the normal copy otherwise', () => {
  const composer = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ChatComposer.ets'), 'utf8')
  assert.match(composer, /\.placeholder\(this\.session\.groupMuted \? \$r\('app\.string\.os_member_muted'\) : \$r\('app\.string\.os_msg_placeholder'\)/)
  assert.match(composer, /Text\(this\.session\.groupMuted \? \$r\('app\.string\.os_member_muted'\) : \$r\('app\.string\.os_msg_placeholder'\)\)/)
})
