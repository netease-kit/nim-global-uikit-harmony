const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function compile(source, globals = {}) {
  const context = { exports: {}, ...globals }
  vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  return context.exports
}
const core = path.join(__dirname, '../../chat_core_os/src/main/ets/utils')
const identity = compile(fs.readFileSync(path.join(core, 'OsIdentity.ets'), 'utf8'))
const search = compile(fs.readFileSync(path.join(core, 'OsPersonSearch.ets'), 'utf8'), { require: () => identity })
function personSearchMethod(source) {
  return source.slice(source.indexOf('  private personSearch('), source.indexOf('  private friends:'))
}
const memberOrder = compile(fs.readFileSync(path.join(__dirname, '../src/main/ets/view/TeamMemberOrder.ets'), 'utf8'), {
  require: () => ({ V2NIMTeamMemberRole: { V2NIM_TEAM_MEMBER_ROLE_OWNER: 1, V2NIM_TEAM_MEMBER_ROLE_MANAGER: 2 } })
})
module.exports = { ...identity, ...search, ...memberOrder, compile, personSearchMethod }
