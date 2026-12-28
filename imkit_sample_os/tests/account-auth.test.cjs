const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js')

test('account login passes the configured token through without MD5', async () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/auth/AccountAuth.ets'), 'utf8')
  const begin = source.indexOf('  static async credential(')
  const end = source.indexOf('  static restore(', begin)
  assert.ok(begin >= 0 && end > begin, 'credential method must exist')
  const context = { exports: {} }
  vm.runInNewContext(ts.transpileModule(`export class AccountAuth {${source.slice(begin, end)}}`,
    { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText, context)
  const credential = await context.exports.AccountAuth.credential(' uikit90 ', 'uikit1234')
  assert.deepEqual({ imAccid: credential.imAccid, imToken: credential.imToken },
    { imAccid: 'uikit90', imToken: 'uikit1234' })
  assert.equal(source.includes('createMd'), false)
})
