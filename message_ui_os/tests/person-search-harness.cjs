const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function load(name) {
  const source = fs.readFileSync(path.join(__dirname, '../../chat_core_os/src/main/ets/utils', name + '.ets'), 'utf8')
  const context = { exports: {}, require: id => id === './OsIdentity' ? load('OsIdentity') : {} }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  return context.exports
}
module.exports = { load }
