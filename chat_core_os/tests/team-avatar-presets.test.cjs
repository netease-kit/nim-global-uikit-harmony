const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const file = path.join(__dirname, '../src/main/ets/config/OsTeamAvatarPresets.ets')
test('five shipped presets preserve legacy URLs and map them to independent local PNGs', () => {
  assert.ok(fs.existsSync(file), 'independent team presets must exist')
  const context = { exports: {}, $r: value => value }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const { OS_TEAM_AVATAR_PRESETS, teamAvatarResource, randomTeamAvatar } = context.exports
  assert.equal(OS_TEAM_AVATAR_PRESETS.length, 5)
  for (const [i, preset] of OS_TEAM_AVATAR_PRESETS.entries()) {
    assert.match(preset, /^https:\/\/s\.netease\.im\/safe\//)
    assert.equal(teamAvatarResource(preset), `app.media.os_team_preset_${i}`)
    assert.ok(fs.statSync(path.join(__dirname, `../src/main/resources/base/media/os_team_preset_${i}.png`)).size > 10000)
  }
  assert.equal(teamAvatarResource('https://custom'), undefined)
  for (let i = 0; i < 50; i++) assert.ok(OS_TEAM_AVATAR_PRESETS.includes(randomTeamAvatar()))
})
test('a historical empty group avatar keeps the existing name/ID fallback; only known preset URLs use local images', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/OsTeamAvatar.ets'), 'utf8')
  const calls = [], context = { exports: {}, OsAvatar: props => calls.push(['fallback', props]),
    teamAvatarResource: value => value === 'preset' ? 'local-png' : undefined, OS_TEAM_AVATAR_PRESETS: ['preset'],
    Image: value => { calls.push(['image', value]); const chain = new Proxy({}, { get: () => () => chain }); return chain }, ImageFit: { Cover: 1 } }
  const body = source.slice(source.indexOf('export struct')).replace('export struct', 'export class').replace(/@Param\s*/g, '')
  vm.runInNewContext(ts.transpileModule(body, { compilerOptions: { module: 1, target: 9 } }).outputText, context)
  const avatar = new context.exports.OsTeamAvatar(); avatar.name = 'Group'; avatar.teamId = 'g'; avatar.build()
  assert.equal(calls[0][0], 'fallback'); assert.equal(calls[0][1].name, 'Group'); assert.equal(calls[0][1].accountId, 'g')
  avatar.avatar = 'preset'; avatar.build(); assert.deepEqual(calls.at(-1), ['image', 'local-png'])
})
