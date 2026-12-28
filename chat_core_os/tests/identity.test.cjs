const assert = require('node:assert/strict')
const test = require('node:test')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/utils/OsIdentity.ets'), 'utf8')
const moduleContext = { exports: {} }
vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText, moduleContext)
const { osDisplayName, osDisplayAvatar, osAvatarName } = moduleContext.exports
const profile = { accountId: 'peer', name: 'Profile Name', avatar: 'https://example.test/new.png' }
const friend = { accountId: 'peer', alias: 'Local Alias', userProfile: { accountId: 'peer', name: 'Old Profile', avatar: 'https://example.test/old.png' } }
const member = { accountId: 'peer', teamNick: 'Team Name' }
test('名片与群成员标题遵循备注、群昵称、资料名、账号的优先顺序', () => {
  assert.equal(osDisplayName('peer', profile, friend, member), 'Local Alias')
  assert.equal(osDisplayName('peer', profile, undefined, member), 'Team Name')
  assert.equal(osDisplayName('peer', profile), 'Profile Name')
  assert.equal(osDisplayName('peer'), 'peer')
})
test('自己的名称忽略本地好友备注，群内仍可展示群昵称', () => {
  assert.equal(osDisplayName('peer', profile, friend, undefined, true), 'Profile Name')
  assert.equal(osDisplayName('peer', profile, friend, member, true), 'Team Name')
})
test('头像占位依据资料名，不受好友备注或群昵称影响', () => {
  assert.equal(osAvatarName('peer', profile, friend), 'Profile Name')
  assert.equal(osAvatarName('peer', undefined, friend), 'Old Profile')
  assert.equal(osAvatarName('peer'), 'peer')
})
test('新资料已清空头像时，不回退到旧好友快照的图片', () => {
  assert.equal(osDisplayAvatar({ ...profile, avatar: '' }, friend), '')
  assert.equal(osDisplayAvatar(profile, friend), profile.avatar)
  assert.equal(osDisplayAvatar(undefined, friend), friend.userProfile.avatar)
})
