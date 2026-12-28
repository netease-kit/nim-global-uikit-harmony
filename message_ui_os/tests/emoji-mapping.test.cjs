const fs = require('node:fs')
const path = require('node:path')
const crypto = require('node:crypto')
const vm = require('node:vm')
const assert = require('node:assert/strict')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const core = path.resolve(__dirname, '../../chat_core_os')
const source = fs.readFileSync(path.join(core, 'src/main/ets/config/OsEmoji.ets'), 'utf8')
const ctx = { exports: {}, $r: name => name }
vm.runInNewContext(ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText, ctx)
const catalog = ctx.exports.OsEmojiCatalog
// 首排固定为旧 Picker（showExpandButton=true）取 QUICK_REACTION_INDEXES 前 6 项的结果；期望值内联，不读取国内源码。
const expectedQuick = [[3, '👌'], [5, '🙏'], [1, '💯'], [21, '✅'], [65, '❤️'], [19, '👍']]
assert.deepEqual(Array.from(catalog.quick(), item => item.index), expectedQuick.map(([index]) => index),
  '首排必须保持旧 nimkit 带展开入口时的准确 6 项')
assert.deepEqual(Array.from(catalog.quick(), item => [item.index, item.token]), expectedQuick,
  '快捷显示语义与点击后返回的真实 SDK index 必须一致')
const all = Array.from(catalog.all())
assert.equal(all.length, 112)
assert.equal(new Set(all.map(item => item.index)).size, 112)
assert.deepEqual(all.map(item => item.index), Array.from({ length: 112 }, (_, i) => i + 1), '全量快捷评论沿用旧默认 provider 的 1..112 目录顺序')
for (let index = 1; index <= 112; index++) {
  const item = catalog.byIndex(index)
  assert.ok(item, `SDK index ${index} 不得丢失`)
  assert.equal(item.icon, `app.media.os_reaction_${String(index).padStart(3, '0')}`)
  assert.ok(item.token.length > 0, `SDK index ${index} 必须具备已核对的语义标签`)
}
// 112 个展示资源的字节一致性锁：逐文件 md5 拼接后再整体 md5，常量内联，不依赖国内目录。
const REACTION_BYTES_DIGEST = 'a2a5e45662586c703a1bf0f61f302b48'
const reactionDigest = crypto.createHash('md5').update(Array.from({ length: 112 }, (_, i) => {
  const file = `os_reaction_${String(i + 1).padStart(3, '0')}.png`
  return crypto.createHash('md5').update(fs.readFileSync(path.join(core, 'src/main/resources/base/media', file))).digest('hex')
}).join('')).digest('hex')
assert.equal(reactionDigest, REACTION_BYTES_DIGEST, '显示资源保持原样，禁止换图错发')
const legacyTokens = ['大笑','开心','色','酷','奸笑','亲','伸舌头','眯眼','可爱','鬼脸','偷笑','喜悦','狂喜','惊讶','流泪','流汗','天使','笑哭','尴尬','惊恐','大哭','烦躁','恐怖','两眼冒星','害羞','睡着','冒星','口罩','OK','好吧','鄙视','难受','不屑','不舒服','愤怒','鬼怪','发怒','生气','不高兴','皱眉','心碎','心动','好的','低级','赞','鼓掌','给力','打你','阿弥陀佛','拜拜','第一','拳头','手掌','剪刀','招手','不要','举着','思考','猪头','不听','不看','不说','猴子','炸弹','睡觉','筋斗云','火箭','救护车','便便'].map(token => `[${token}]`)
assert.deepEqual(Array.from(catalog.input(), item => item.token), all.map(item => item.token),
  '输入菜单与快捷评论共用同一套 1..112 评论表情，从 💯 开始')
legacyTokens.forEach((token, i) => {
  const input = catalog.fromToken(token)
  assert.equal(input.index, i + 1)
  assert.equal(input.icon, `app.media.os_emoji_${String(i).padStart(3, '0')}`, '旧输入 token 与旧资源保持兼容展示')
})
all.forEach(item => {
  assert.equal(catalog.fromToken(item.token)?.index, item.index, '新输入 token 映射同一套评论资源')
})
assert.equal(catalog.compat().length, 181, '解析目录同时保留旧 69 项与新 112 项')
assert.equal(catalog.tokens().length, 181)
assert.equal(catalog.byIndex(0), undefined)
assert.equal(catalog.byIndex(113), undefined)
assert.equal(catalog.fromToken('[不存在]'), undefined)
const copy = catalog.all()
copy.pop()
assert.equal(catalog.all().length, 112, '展示排序结果不能修改内部目录')
console.log('PASS emoji mapping: 112 unified input/reaction resources, inlined six-item quick order, 69 legacy tokens preserved')
