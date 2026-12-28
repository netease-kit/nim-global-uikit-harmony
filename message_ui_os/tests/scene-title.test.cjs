const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm'), assert = require('node:assert/strict')
const ts = require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MessagePresentation.ets'), 'utf8')
const context = { exports: {}, require: () => ({}) }
vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText, context)
const { messageSceneTitle } = context.exports
assert.equal(messageSceneTitle('347|1|17522', '347|1|17522'), '')
assert.equal(messageSceneTitle('Emma Wilson', '347|1|17522'), 'Emma Wilson')
assert.equal(messageSceneTitle('', '347|1|17522'), '')
assert.equal(messageSceneTitle('Support | Level 2', '347|1|17522'), 'Support | Level 2')
console.log('PASS: resolved names remain visible; internal conversation ID is never used as a title fallback')
