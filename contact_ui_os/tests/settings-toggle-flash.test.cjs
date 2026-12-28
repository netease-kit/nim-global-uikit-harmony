const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const { deferred, settle } = require('./state-harness.cjs')

function harness(local) {
  let account = 'self', pin = false, mute = 0
  const listeners = new Map(), calls = []
  const emitter = { on: (name, fn) => listeners.set(name, fn), off: name => listeners.delete(name) }
  const service = Object.assign({}, emitter, {
    getConversation: async id => ({ conversationId: id, stickTop: pin }),
    stickTopConversation: async (id, value) => { calls.push(['pin', value]); pin = value }
  })
  const getMute = 'getTeamMessageMuteMode'
  const setMute = 'setTeamMessageMuteMode'
  const settings = Object.assign({}, emitter, {
    [getMute]: async () => mute,
    [setMute]: async (...args) => { mute = args.at(-1); calls.push(['mute', mute]) }
  })
  const core = { localConversation: local, sdk: { loginService: { getLoginUser: () => account },
    conversationIdUtil: { parseConversationTargetId: () => 'peer' }, settingService: settings,
    localConversationService: service, conversationService: service } }
  const type = 'TeamConversationSettings'
  const enums = { V2NIMErrorCode: { V2NIM_ERROR_CODE_RESOURCE_NOT_EXIST: 191006 },
    V2NIMTeamType: { V2NIM_TEAM_TYPE_NORMAL: 1 },
    V2NIMTeamMessageMuteMode: { V2NIM_TEAM_MESSAGE_MUTE_MODE_OFF: 0, V2NIM_TEAM_MESSAGE_MUTE_MODE_ON: 1 } }
  const source = fs.readFileSync(path.join(__dirname, `../src/main/ets/view/${type}.ets`), 'utf8')
    .replace(/@(ObservedV2|Trace|Computed)\s*/g, '')
  const context = { exports: {}, require: name => name.includes('chat_core_os') ? { ChatCore: core } :
    name === './TeamConversationId' ? { teamConversationId: () => 'team:g' } : enums }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const state = new context.exports[type]()
  return { state, core, service, settings, calls, getMute, setMute,
    attach: () => state.attach('g', 1),
    emitPin: value => listeners.get('onConversationChanged')?.([{ conversationId: 'team:g', stickTop: value }]),
    emitMute: value => listeners.get('onTeamMessageMuteModeChanged')?.('g', 1, value),
    setAccount: value => account = value }
}

for (const local of [true, false]) {
  const prefix = `team ${local ? 'local' : 'cloud'}`
  test(`${prefix}: pin paints immediately, preserves SDK entity, and ignores stale reads and echoes`, async () => {
    const h = harness(local); h.attach(); await settle()
    const entity = h.state.conversation, write = deferred(), read = deferred()
    let writes = 0
    h.service.stickTopConversation = () => { writes++; return write.promise }
    h.service.getConversation = () => read.promise
    const running = h.state.setPinned(true)
    assert.equal(h.state.pinned, true, 'click must publish the target before the SDK completes')
    assert.equal(h.state.conversation, entity)
    assert.equal(entity.stickTop, false, 'optimistic UI must never mutate an SDK DTO')
    await h.state.setPinned(true); await h.state.setPinned(false)
    assert.equal(writes, 1)
    write.resolve(); await settle()
    read.resolve(entity); await running
    assert.equal(h.state.pinned, true, 'a stale query must not flash the switch back')
    assert.equal(h.state.busy, false)
    await h.state.setPinned(true); assert.equal(writes, 1)
    h.emitPin(true); assert.equal(h.state.pinned, true)
    h.emitPin(false); assert.equal(h.state.pinned, false, 'later SDK changes resume normal projection')
    h.state.detach()
  })
  test(`${prefix}: notifications paint immediately and only a failed write rolls them back`, async () => {
    const h = harness(local); h.attach(); await settle()
    const write = deferred(); let writes = 0
    h.settings[h.setMute] = () => { writes++; return write.promise }
    const running = h.state.setNotifications(false)
    assert.equal(h.state.notifications, false)
    assert.equal(h.state.muteMode, 0, 'raw SDK mode stays authoritative')
    await h.state.setNotifications(false); assert.equal(writes, 1)
    h.emitMute(0); assert.equal(h.state.notifications, false)
    write.reject(Error('offline')); await running
    assert.equal(h.state.notifications, true)
    assert.equal(h.state.failed, true)
    assert.equal(h.state.busy, false)
    h.state.detach()
  })
  test(`${prefix}: a late initial mute read cannot undo a newer notification action`, async () => {
    const h = harness(local), oldRead = deferred(), write = deferred()
    h.settings[h.getMute] = () => oldRead.promise
    h.attach(); await settle()
    h.emitMute(0)
    h.settings[h.setMute] = () => write.promise
    const running = h.state.setNotifications(false)
    oldRead.resolve(0); await settle()
    assert.equal(h.state.notifications, false)
    h.settings[h.getMute] = async () => 0
    write.resolve(); await running
    assert.equal(h.state.notifications, false)
    await h.state.setNotifications(false)
    h.emitMute(1); assert.equal(h.state.notifications, false)
    h.emitMute(0); assert.equal(h.state.notifications, true)
    h.state.detach()
  })
  test(`${prefix}: failed pin rolls back; a detached transaction cannot touch a new attachment`, async () => {
    const h = harness(local); h.attach(); await settle()
    const failed = deferred(); h.service.stickTopConversation = () => failed.promise
    const running = h.state.setPinned(true)
    assert.equal(h.state.pinned, true)
    failed.reject(Error('offline')); await running
    assert.equal(h.state.pinned, false); assert.equal(h.state.failed, true)
    const old = deferred(); h.service.stickTopConversation = () => old.promise
    const obsolete = h.state.setPinned(true)
    h.state.detach(); h.attach(); await settle()
    old.reject(Error('late')); await obsolete
    assert.equal(h.state.pinned, false); assert.equal(h.state.failed, false); assert.equal(h.state.busy, false)
    h.state.detach()
  })
  test(`${prefix}: a rejected write restores the pre-click display even after SDK echoes the target`, async () => {
    const h = harness(local); h.attach(); await settle()
    const pinWrite = deferred(); h.service.stickTopConversation = () => pinWrite.promise
    const pinning = h.state.setPinned(true)
    h.emitPin(true)
    pinWrite.reject(Error('write failed')); await pinning
    assert.equal(h.state.pinned, false)
    assert.equal(h.state.failed, true)
    const muteWrite = deferred(); h.settings[h.setMute] = () => muteWrite.promise
    const muting = h.state.setNotifications(false)
    h.emitMute(1)
    muteWrite.reject(Error('write failed')); await muting
    assert.equal(h.state.notifications, true)
    assert.equal(h.state.failed, true)
    h.state.detach()
  })
}

test('busy settings block hit testing without disabling or fading the ready switch', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamWidgets.ets'), 'utf8')
  const setting = source.slice(source.indexOf('export struct TeamSetting'), source.indexOf('export struct TeamAvatar'))
  assert.match(setting, /@Param blocked: boolean = false/)
  assert.match(setting, /\.hitTestBehavior\(this\.blocked \? HitTestMode\.Block : HitTestMode\.Default\)/)
  assert.match(setting, /this\.available && !this\.blocked && value !== this\.checked/)
  assert.match(setting, /\.enabled\(this\.available\)/)
  assert.match(setting, /\.opacity\(this\.available \? 1 : 0\.4\)/)
  const handler = setting.slice(setting.indexOf('.onChange(value => {') + '.onChange(value => {'.length,
    setting.indexOf('\n          })'))
  const dispatches = []
  const toggle = { available: true, blocked: false, checked: true, onToggle: value => dispatches.push(value) }
  const change = new Function('value', handler).bind(toggle)
  change(true) // Native isOn echo.
  toggle.blocked = true; change(false) // A callback queued before hit testing was blocked.
  toggle.blocked = false; change(false)
  assert.deepEqual(dispatches, [false])
})

test('TeamPages group settings no longer show notification or Pin Chat switches', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/TeamPages.ets'), 'utf8')
  assert.doesNotMatch(source, /TeamSetting\(\{ title: \$r\('app\.string\.os_notifications'\)/)
  assert.doesNotMatch(source, /TeamSetting\(\{ title: \$r\('app\.string\.os_team_pin_chat'\)/)
})
