const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path')
test('message multi-select checkbox aligns with the sender avatar or bubble center instead of the row bottom', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/main/ets/view/MessageRow.ets'), 'utf8')
  assert.match(source, /hasSelectionAvatar\(\): boolean/)
  assert.match(source, /\.alignSelf\(this\.hasSelectionAvatar\(\) \? ItemAlign\.Start : ItemAlign\.Center\)/)
  assert.match(source, /\.margin\(\{ top: this\.hasSelectionAvatar\(\) \? 6 : 0 \}\)/)
})
