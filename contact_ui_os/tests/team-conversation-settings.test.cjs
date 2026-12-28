const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const path = require('node:path')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { deferred, settle } = require('./state-harness.cjs')
function emitter() {
  const events = new Map()
  return { on: (key, fn) => { events.set(key, fn) }, off: key => events.delete(key), emit: (key, ...args) => events.get(key)?.(...args), events }
}
function harness(local = true) {
  let account = 'self', pinned = false, muted = 0
  const calls = []
  const service = Object.assign(emitter(), { getConversation: async id => ({ conversationId: id, stickTop: pinned }), stickTopConversation: async (id, value) => { calls.push(['pin', id, value]); pinned = value } })
  const cloud = Object.assign(emitter(), { getConversation: async id => ({ conversationId: id, stickTop: pinned }), stickTopConversation: async (id, value) => { calls.push(['cloudPin', id, value]); pinned = value } })
  const settings = Object.assign(emitter(), { getTeamMessageMuteMode: async () => muted, setTeamMessageMuteMode: async (id, type, value) => { calls.push(['mute', id, type, value]); muted = value } })
  const core = { localConversation: local, sdk: { localConversationService: service, conversationService: cloud, settingService: settings, loginService: { getLoginUser: () => account }, conversationIdUtil: { teamConversationId: id => 'team:' + id, superTeamConversationId: id => 'super:' + id } } }
  const module = { exports: {} }
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamConversationSettings.ets'), 'utf8').replace(/@ObservedV2\s*/g, '').replace(/@Trace\s*/g, '').replace(/@Computed\s*/g, '')
  const mocks = { '@nimsdk/base': { V2NIMErrorCode: { V2NIM_ERROR_CODE_RESOURCE_NOT_EXIST: 191006 }, V2NIMTeamType: { V2NIM_TEAM_TYPE_NORMAL: 1, V2NIM_TEAM_TYPE_SUPER: 2 }, V2NIMTeamMessageMuteMode: { V2NIM_TEAM_MESSAGE_MUTE_MODE_OFF: 0, V2NIM_TEAM_MESSAGE_MUTE_MODE_ON: 1 } }, '@nimkit-overseas/chat_core_os': { ChatCore: core } }
  const ids = { exports: {} }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamConversationId.ets'), 'utf8'),
    { compilerOptions: { target: 9, module: 1 } }).outputText, { exports: ids.exports, require: id => mocks[id] })
  mocks['./TeamConversationId'] = ids.exports
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: 9, module: 1 } }).outputText, { exports: module.exports, require: id => mocks[id] })
  return { state: new module.exports.TeamConversationSettings(), core, service, cloud, settings, calls, setAccount: id => account = id }
}
test('group notifications invert personal mute and local pin keeps existing SDK semantics', async () => {
  const h = harness(); h.state.attach('g', 1); await settle()
  assert.equal(h.state.muteMode, 0)
  await h.state.setNotifications(false)
  assert.deepEqual(h.calls[0], ['mute', 'g', 1, 1])
  await h.state.setPinned(true)
  assert.deepEqual(h.calls[1], ['pin', 'team:g', true])
  assert.equal(h.state.conversation.stickTop, true)
  h.state.detach()
  assert.equal(h.service.events.size + h.settings.events.size, 0)
})
test('cloud conversation mode pins via cloud service and rejects stale account operations', async () => {
  const h = harness(false); h.state.attach('g', 1); await settle()
  await h.state.setPinned(true)
  assert.equal(h.calls[0][0], 'cloudPin')
  h.setAccount('other'); await h.state.setPinned(false)
  assert.equal(h.calls.length, 1)
  h.state.detach()
  assert.equal(h.cloud.events.size + h.settings.events.size, 0)
})
test('late load cannot overwrite a newer SDK listener result or a detached page', async () => {
  const h = harness(); const pending = deferred()
  h.service.getConversation = () => pending.promise
  h.state.attach('g', 1)
  h.service.emit('onConversationChanged', [{ conversationId: 'team:g', stickTop: true }])
  pending.resolve({ conversationId: 'team:g', stickTop: false }); await settle()
  assert.equal(h.state.conversation.stickTop, true)
  h.state.detach()
  assert.equal(h.state.conversation, undefined)
})
test('same account SDK replacement invalidates in-flight setting work', async () => {
  const h = harness(); const pending = deferred()
  h.service.getConversation = () => pending.promise
  h.state.attach('g', 1)
  h.core.sdk = { ...h.core.sdk }
  pending.resolve({ conversationId: 'team:g', stickTop: true }); await settle()
  assert.equal(h.state.conversation, undefined)
  h.state.detach()
  assert.equal(h.service.events.size + h.settings.events.size, 0)
})

test('callback captured by an old registration cannot change the next page session', async () => {
  const h = harness(); h.state.attach('g', 1); await settle()
  const old = h.service.events.get('onConversationChanged')
  h.state.attach('g', 1); await settle()
  old([{ conversationId: 'team:g', stickTop: true }])
  assert.equal(h.state.conversation.stickTop, false)
  h.service.emit('onConversationDeleted', ['team:g'])
  assert.equal(h.state.conversation, undefined)
  h.state.detach()
})

for (const local of [true, false]) {
  test(`${local ? 'local' : 'cloud'} missing conversation is normal while notification settings remain usable`, async () => {
    const h = harness(local)
    const service = local ? h.service : h.cloud
    service.getConversation = async () => { throw { code: 191006 } }
    h.state.attach('g', 1); await settle()
    assert.equal(h.state.conversation, undefined)
    assert.equal(h.state.failed, false)
    assert.equal(h.state.muteMode, 0)
    await h.state.setPinned(true)
    assert.equal(h.calls.length, 0)
    await h.state.setNotifications(false)
    assert.deepEqual(h.calls[0], ['mute', 'g', 1, 1])
    assert.equal(h.state.muteMode, 1)
    assert.equal(h.state.failed, false)
    service.emit('onConversationCreated', { conversationId: 'team:g', stickTop: false })
    assert.equal(h.state.conversation.conversationId, 'team:g')
    h.state.detach()
  })
}
test('conversation errors other than the public resource-not-exist code stay visible', async () => {
  const h = harness(); h.service.getConversation = async () => { throw { code: 191005 } }
  h.state.attach('g', 1); await settle()
  assert.equal(h.state.failed, true)
  assert.equal(h.state.muteMode, 0)
  h.state.detach()
})
test('a missing-conversation query returned after a created notification cannot clear the real SDK entity', async () => {
  const h = harness(); const pending = deferred()
  h.service.getConversation = () => pending.promise
  h.state.attach('g', 1)
  const created = { conversationId: 'team:g', stickTop: true }
  h.service.emit('onConversationCreated', created)
  pending.reject({ code: 191006 }); await settle()
  assert.equal(h.state.conversation, created)
  assert.equal(h.state.failed, false)
  h.state.detach()
})
test('a real notification read failure remains visible even when no conversation exists', async () => {
  const h = harness(); h.service.getConversation = async () => { throw { code: 191006 } }
  h.settings.getTeamMessageMuteMode = async () => { throw { code: 191005 } }
  h.state.attach('g', 1); await settle()
  assert.equal(h.state.failed, true)
  assert.equal(h.state.muteMode, undefined)
  h.state.detach()
})
test('normal and super settings use the matching native ID for query, pin and notification type', async () => {
  for (const [type, id] of [[1, 'team:g'], [2, 'super:g']]) {
    const h = harness(); h.state.attach('g', type); await settle()
    assert.equal(h.state.conversation.conversationId, id)
    await h.state.setPinned(true)
    assert.equal(h.calls[0][1], id)
    await h.state.setNotifications(false)
    assert.deepEqual(h.calls[1], ['mute', 'g', type, 1])
    h.state.detach()
  }
})

for (const local of [true, false]) {
  test(`team ${local ? 'local' : 'cloud'} switch state echo never resubmits a successful pin or unpin`, async () => {
    const h = harness(local), service = local ? h.service : h.cloud
    let pinned = true, writes = 0
    service.getConversation = async () => ({ conversationId: 'team:g', stickTop: pinned })
    service.stickTopConversation = async (id, value) => {
      writes++
      if (!value && !pinned) throw Error('conversation is not stick top')
      pinned = value
      service.emit('onConversationChanged', [{ conversationId: id, stickTop: value }])
    }
    h.state.attach('g', 1); await settle()
    await h.state.setPinned(false)
    await h.state.setPinned(false) // Native Toggle replays isOn after the SDK result is published.
    assert.equal(writes, 1)
    assert.equal(h.state.failed, false)
    assert.equal(h.state.conversation.stickTop, false)
    await h.state.setPinned(true); await h.state.setPinned(true)
    assert.equal(writes, 2)
    assert.equal(h.state.conversation.stickTop, true)
    h.state.detach()
  })
}
test('team notification state echo does not reissue SDK writes', async () => {
  const h = harness(); let mode = 0, writes = 0
  h.settings.getTeamMessageMuteMode = async () => mode
  h.settings.setTeamMessageMuteMode = async (id, type, value) => { writes++; mode = value }
  h.state.attach('g', 1); await settle()
  await h.state.setNotifications(true)
  assert.equal(writes, 0)
  await h.state.setNotifications(false); await h.state.setNotifications(false)
  assert.equal(writes, 1); assert.equal(h.state.muteMode, 1)
  await h.state.setNotifications(true); await h.state.setNotifications(true)
  assert.equal(writes, 2); assert.equal(h.state.muteMode, 0)
  h.state.detach()
})
