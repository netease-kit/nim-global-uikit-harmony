const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/ConversationRow.ets'), 'utf8')
function row(pinned, muted = false) {
  const helpers = source.slice(source.indexOf('  private muteLabel('),source.indexOf('  @Builder'))
  const start = source.indexOf('  private swipeTray('), end = source.indexOf('\n  @Builder',start)
  const calls = source.slice(start,end).split('\n').filter(line=>line.trim().startsWith('this.swipeButton(')).join('\n')
  const actions = [], buttons = [], env = { exports:{}, $r:key=>key, actions, buttons }
  vm.runInNewContext(ts.transpileModule(`export class Row { model={conversation:{stickTop:${pinned},mute:${muted}}}; onPin=m=>actions.push(['pin',m]); onMute=m=>actions.push(['mute',m]); onDelete=m=>actions.push(['delete',m]); swipeButton(...args){buttons.push(args)}; ${helpers} tray(){${calls}} }`,{compilerOptions:{module:1,target:9}}).outputText,env)
  const value = new env.exports.Row();value.tray();return { value,buttons,actions }
}
test('conversation rows expose swipe only and register no long-press context menu', () => {
  assert.equal(/bindContextMenu|ResponseType\.LongPress|contextActions\(/.test(source),false,'remove long-press entry and implementation')
  assert.ok(source.includes('.swipeAction('),'retain native swipe')
})
test('swipe exposes pin, mute and delete; pin toggles its icon and forwards the original model', () => {
  for (const pinned of [false,true]) {
    const h=row(pinned)
    assert.equal(h.buttons.length,3,'pin must be reachable beside mute and delete')
    const pin=h.buttons.find(b=>b[1]===(pinned?'app.string.os_unpin':'app.string.os_pin'))
    assert.ok(pin)
    assert.equal(pin[0],pinned?'app.media.os_conversation_swipe_unpin':'app.media.os_conversation_swipe_pin')
    assert.equal(pin[2],'app.color.os_pin_action')
    pin[3]();assert.equal(h.actions[0][0],'pin');assert.equal(h.actions[0][1],h.value.model)
  }
})
test('swipe keeps mute, pin, delete order in all four conversation states', () => {
  for (const pinned of [false, true]) for (const muted of [false, true]) {
    const h = row(pinned, muted)
    assert.deepEqual(h.buttons.map(b => b[4]), ['mute', 'pin', 'delete'])
    assert.deepEqual(h.buttons.map(b => b[2]), ['app.color.os_muted_action', 'app.color.os_pin_action', 'app.color.os_danger'])
    assert.equal(h.buttons[0][0], muted ? 'app.media.os_conversation_swipe_unmute' : 'app.media.os_conversation_swipe_mute')
    h.buttons[0][3](); h.buttons[2][3]()
    assert.deepEqual(h.actions.map(a => a[0]), ['mute', 'delete'])
    assert.ok(h.actions.every(a => a[1] === h.value.model))
  }
})
test('the pin event closes native swipe before invoking the existing SDK action', () => {
  const list=fs.readFileSync(path.join(__dirname,'../src/main/ets/view/ConversationListPage.ets'),'utf8')
  const body=list.match(/onPin: \(item: ConversationModel\) => \{([^}]+)\}/)[1]
  const actions=[], scope={scroller:{closeAllSwipeActions:()=>actions.push('close')},onPin:()=>actions.push('pin')}
  new Function('item',body).call(scope,{})
  assert.deepEqual(actions,['close','pin'])
})

test('holding a row cannot fall through to an ordinary click when the context menu is removed', () => {
  const row=source.slice(source.indexOf('  private rowSurface()'),source.indexOf('\n  build()'))
  assert.equal(/\.onClick\(\(\) => this\.onOpen/.test(row),false,'unbounded click fires when long press releases')
  assert.ok(row.includes('GestureMode.Exclusive'))
  assert.ok(row.includes('TapGesture().onAction(() => this.onOpen(this.model))'))
})
