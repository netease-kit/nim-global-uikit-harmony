const test = require('node:test')
const assert = require('node:assert/strict')
const { harness, message } = require('./state-harness.cjs')
for (const replying of [false, true]) {
  test(`SDK upload progress updates the current model and ignores a detached login (reply=${replying})`, async () => {
    const h = harness(), session = h.state.session('p2p:peer')
    await h.state.openChat(session)
    const model = new h.MessageModel(message({ isSelf: true, sendingState: 2, messageType: 1, attachment: { url: 'image' } }))
    model.transferProgress = 100; session.messages = [model]
    let progress, complete
    h.sdk.messageService[replying ? 'replyMessage' : 'sendMessage'] = async (_message, _target, _params, callback) => {
      assert.equal(model.transferProgress, 0, 'retry must clear the previous attempt')
      progress = callback
      return new Promise(resolve => complete = () => resolve({ message: { ...model.message, sendingState: 1 } }))
    }
    const sending = h.state.sendPrepared(session, model.message, replying ? message({ messageClientId: 'original' }) : undefined)
    await new Promise(resolve => setImmediate(resolve))
    progress(.45); assert.equal(model.transferProgress, 45)
    h.state.constructor.detach(); progress(.7); assert.equal(model.transferProgress, 45)
    complete(); assert.equal(await sending, false)
  })
}
