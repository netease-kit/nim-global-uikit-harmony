const test = require('node:test')
const assert = require('node:assert/strict')
const { harness } = require('./state-harness.cjs')

for (const action of ['chooseMedia', 'captureMedia']) {
  test(`${action} respects disabled composer and reports genuine platform failures`, async () => {
    const { state } = harness()
    assert.equal(typeof state[action], 'function')
    const calls = []
    state.platform = { [action]: async session => { calls.push(session); return false } }
    const session = { inputAllowed: false, actionFailed: false }
    await state[action](session)
    assert.equal(calls.length, 0)
    session.inputAllowed = true
    await state[action](session)
    assert.deepEqual(calls, [session])
    assert.equal(session.actionFailed, false, 'cancel is not a sending failure')
    state.platform[action] = async () => { throw Error('picker failed') }
    await state[action](session)
    assert.equal(session.actionFailed, true)
  })
}
