const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm')
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const view = path.join(__dirname, '../src/main/ets/view')
function compile(file, imports = {}) {
  const output = { exports: {}, require: name => imports[name] }
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(view, file), 'utf8'), {
    compilerOptions: { target: 9, module: 1 }
  }).outputText, output)
  return output.exports
}
const rows = compile('ContactSectionRows.ets')
function strategy(locale = 'en', adapter = hostAdapter()) {
  const { ContactIndexStrategy } = compile('ContactIndex.ets', { './ContactSectionRows': rows })
  return new ContactIndexStrategy(locale, adapter)
}
// Han keys and Arabic labels are fixtures; only API 17 device output can validate platform ICU data.
function hostAdapter() {
  const keys = new Map([['张三', 'zhang san'], ['张安', 'zhang an'], ['李四', 'li si'], ['张Ali', 'zhang Ali'], ['𠀀明', 'he ming']])
  const collators = new Map()
  return {
    diagnostics: [], arabicLabels: ['ا', 'م', 'ي'], hanAvailable: true, latinAvailable: true,
    normalize: s => s.normalize('NFC'), isLetter: s => /^\p{L}/u.test(s), isHan: s => /^\p{Script=Han}/u.test(s),
    latinKey: s => (keys.get(s) ?? s).normalize('NFD').replace(/\p{M}/gu, '').replaceAll('Ł', 'L').replaceAll('Æ', 'AE').replaceAll('ß', 'ss'),
    arabicSection: s => /^[اأإآ]/u.test(s) ? 'ا' : s.startsWith('م') ? 'م' : s.startsWith('ي') ? 'ي' : '',
    compare: (locale, variant, a, b) => {
      const key = `${locale}:${variant}`
      if (!collators.has(key)) collators.set(key, new Intl.Collator(locale, { usage: 'sort', sensitivity: variant ? 'variant' : 'base', numeric: true }))
      return collators.get(key).compare(a, b)
    }
  }
}
const item = (accountId, name) => ({ accountId, name })
const project = (s, items) => s.project(items, x => x.name, x => x.accountId)
const values = xs => Array.from(xs)

test('EN and ZH put Han in hash and group Latin accents while retaining original SDK references', () => {
  const sdk = [item('z', '张三'), item('e', 'Élodie'), item('a', 'Åsa'), item('l', '李四'), item('ar', 'محمد'), item('emoji', '🙂Alice')]
  for (const locale of ['en', 'zh-CN']) {
    const snapshot = project(strategy(locale), sdk)
    assert.deepEqual(values(snapshot.rail), ['A', 'E', 'م', '#'])
    assert.equal(snapshot.sectionById.get('ar'), 'م')
    assert.equal(snapshot.sectionById.get('z'), '#')
    snapshot.items.forEach(x => assert.equal(x, sdk.find(original => original.accountId === x.accountId)))
    snapshot.rows.forEach((row, i) => assert.equal(row.item, snapshot.items[i]))
    assert.deepEqual(values(sdk).map(x => x.accountId), ['z', 'e', 'a', 'l', 'ar', 'emoji'])
  }
})

test('AR orders native Arabic groups before Latin and hash; language switch creates coherent snapshot', () => {
  const sdk = [item('z', '张三'), item('m', 'محمد'), item('a', 'أحمد'), item('latin', 'Alice'), item('n', '123')]
  const old = project(strategy('en'), sdk)
  const current = project(strategy('ar'), sdk)
  assert.deepEqual(values(current.rail), ['ا', 'م', 'A', '#'])
  assert.equal(current.rows[0].section, 'ا')
  assert.equal(old.sectionById.get('m'), 'م')
  assert.deepEqual(values(old.rail), ['A', 'ا', 'م', '#'])
  assert.equal(current.sectionById.get('m'), 'م')
  for (const label of current.rail) assert.equal(current.rows[current.firstRowBySection.get(label)].section, label)
})

test('Han hash, explicit numeric collation, and account IDs define stable order', () => {
  const sdk = [item('b', 'Alex'), item('10', 'Alice10'), item('za', '张安'), item('2', 'Alice2'), item('z', '张三'), item('a', 'Alex'), item('zoe', 'Zoe')]
  const expected = ['a', 'b', '2', '10', 'zoe', 'z', 'za']
  for (const source of [sdk, [...sdk].reverse(), [sdk[3], sdk[1], sdk[6], sdk[0], sdk[4], sdk[2], sdk[5]]]) {
    assert.deepEqual(values(project(strategy(), source).items).map(x => x.accountId), expected)
  }
})

test('leading controls and whitespace are ignored without skipping punctuation or changing display data', () => {
  const sdk = [item('nfc', 'E\u0301lodie'), item('ctrl', ' \uFEFF\u200F\u061C\u202E\u2066张三 '), item('num', '١٢٣Alice'), item('punc', '_Bob'), item('empty', ''), item('han', '𠀀明')]
  const snapshot = project(strategy(), sdk)
  assert.equal(snapshot.sectionById.get('nfc'), 'E')
  assert.equal(snapshot.sectionById.get('ctrl'), '#')
  assert.equal(snapshot.sectionById.get('han'), '#')
  for (const id of ['num', 'punc', 'empty']) assert.equal(snapshot.sectionById.get(id), '#')
  assert.equal(sdk[1].name, ' \uFEFF\u200F\u061C\u202E\u2066张三 ')
})

test('filtered jump indexes use current snapshot and retained row headers survive rename and clear', () => {
  const s = strategy(), sdk = [item('a', 'Alice'), item('b', 'Bob'), item('c', 'Cat')]
  const old = project(s, sdk), retained = old.rows[2]
  const filtered = project(s, sdk.slice(1))
  assert.equal(filtered.jumpIndex('C', 2), 3)
  assert.equal(filtered.jumpIndex('A', 2), -1)
  sdk[2].name = '张三'
  const renamed = project(s, sdk.slice(2))
  assert.equal(renamed.rows[0].section, '#')
  assert.equal(renamed.jumpIndex('#'), 0)
  assert.equal(project(s, []).rows.length, 0)
  assert.equal(retained.section, 'C')
  assert.equal(retained.startsSection, true)
  assert.equal(retained.item, sdk[2])
})

test('projection extracts and transforms names once per item, never in sort comparisons', () => {
  const adapter = hostAdapter(), transform = adapter.latinKey
  let transforms = 0, names = 0, ids = 0
  adapter.latinKey = s => { transforms++; return transform(s) }
  const s = strategy('en', adapter), sdk = Array.from({ length: 2048 }, (_, i) => item(`${i}`, `Alice${2048-i}`))
  const snapshot = s.project(sdk, x => { names++; return x.name }, x => { ids++; return x.accountId })
  assert.equal(transforms, sdk.length)
  assert.equal(names, sdk.length)
  assert.equal(ids, sdk.length)
  assert.equal(snapshot.rows.length, sdk.length)
  assert.deepEqual(values(snapshot.rail), ['A'])
})

test('unavailable capabilities and unresolved Han are explicit; ASCII remains usable', () => {
  const adapter = hostAdapter()
  adapter.hanAvailable = false; adapter.latinAvailable = false; adapter.arabicLabels = []
  adapter.diagnostics.push('han-latin-unavailable', 'latin-ascii-unavailable', 'arabic-index-unavailable')
  adapter.latinKey = s => s
  const snapshot = project(strategy('ar', adapter), [item('han', '张三'), item('ascii', 'Alice'), item('arabic', 'محمد')])
  assert.deepEqual(values(snapshot.rail), ['A', '#'])
  assert.equal(snapshot.sectionById.get('han'), '#')
  assert.ok(snapshot.diagnostics.includes('han-latin-unavailable'))
  assert.ok(!snapshot.diagnostics.includes('han-transliteration-unresolved'), 'Han is intentionally grouped in #')
  assert.equal(snapshot.complete, false)
})

function nativeHarness(options = {}) {
  const calls = { ids: 0, constructors: [], collators: [], index: [], transforms: 0, normalizations: 0 }
  const i18n = {
    Transliterator: {
      getAvailableIDs: () => { calls.ids++; return options.ids ?? ['Han-Latin', 'Latin-ASCII'] },
      getInstance: id => { calls.constructors.push(id); return { transform: s => { calls.transforms++; if (options.transformError) throw Error('runtime failure'); return id === 'Han-Latin' ? s.replaceAll('张三', 'zhāng sān') : s.normalize('NFD').replace(/\p{M}/gu, '') } } }
    },
    NormalizerMode: { NFC: 0 }, Normalizer: { getInstance: () => ({ normalize: s => { calls.normalizations++; return s.normalize('NFC') } }) },
    Unicode: { isLetter: s => options.asciiOnlyUnicode ? /^[A-Za-z]$/.test(s) : /^\p{L}/u.test(s),
      isIdeograph: s => options.asciiOnlyUnicode ? false : /^\p{Script=Han}/u.test(s) },
    getInstance: locale => { calls.index.push(locale); if (options.indexError) throw Error('missing'); return {
      getIndexList: () => ['...', 'ا', 'م', 'A', '123', '…', 'ي', '...'], getIndex: s => s.startsWith('م') ? 'م' : 'ا'
    } }
  }
  const intl = { Collator: class {
    constructor(locale, config) { calls.collators.push([locale, config]); this.delegate = new Intl.Collator(locale, config) }
    compare(a, b) { return this.delegate.compare(a, b) }
  } }
  const pure = compile('ContactIndex.ets', { './ContactSectionRows': rows })
  const native = compile('ContactIndexNative.ets', { './ContactIndex': pure, '@kit.LocalizationKit': { i18n, intl } })
  return { calls, strategy: native.createContactIndexStrategy(options.locale ?? 'ar') }
}

test('native adapter enumerates exact transliterator IDs once and filters non-Arabic index labels', () => {
  const { strategy: s, calls } = nativeHarness()
  const snapshot = project(s, [item('z', '张三'), item('m', 'محمد'), item('e', 'Élodie')])
  assert.equal(calls.ids, 1)
  assert.deepEqual(calls.constructors, ['Latin-ASCII'])
  assert.deepEqual(calls.index, ['ar'])
  assert.deepEqual(values(snapshot.rail), ['م', 'E', '#'])
  assert.equal(snapshot.complete, true)
  project(s, [item('a', 'Alice')])
  assert.equal(calls.ids, 1)
  assert.ok(calls.collators.every(([locale, config]) => ['en', 'ar'].includes(locale) && config.numeric === true && config.usage === 'sort'))
})

test('device ASCII-only Unicode classification cannot hide Han, accents or native Arabic groups', () => {
  const { strategy: s } = nativeHarness({ asciiOnlyUnicode: true })
  const snapshot = project(s, [item('han', '张三'), item('accent', 'Élodie'), item('arabic', 'محمد'), item('number', '١٢٣')])
  assert.equal(snapshot.sectionById.get('han'), '#')
  assert.equal(snapshot.sectionById.get('accent'), 'E')
  assert.equal(snapshot.sectionById.get('arabic'), 'م')
  assert.equal(snapshot.sectionById.get('number'), '#')
  assert.equal(snapshot.complete, true)
})

test('native capability failures preserve ASCII and report incomplete snapshot', () => {
  const { strategy: s, calls } = nativeHarness({ ids: ['Any-Latin'], indexError: true })
  const snapshot = project(s, [item('z', '张三'), item('a', 'Alice'), item('m', 'محمد')])
  assert.deepEqual(calls.constructors, [])
  assert.deepEqual(values(snapshot.rail), ['A', '#'])
  assert.equal(snapshot.complete, false)
  for (const diagnostic of ['latin-ascii-unavailable', 'arabic-index-unavailable']) {
    assert.ok(snapshot.diagnostics.includes(diagnostic))
  }
})

test('native per-name transform failure is observable and does not drop SDK entities', () => {
  const { strategy: s } = nativeHarness({ transformError: true })
  const sdk = [item('z', '张三'), item('a', 'Alice')]
  const snapshot = project(s, sdk)
  assert.equal(snapshot.items.length, 2)
  assert.equal(snapshot.sectionById.get('a'), 'A')
  assert.ok(snapshot.diagnostics.includes('latin-ascii-transform-failed'))
  assert.equal(snapshot.complete, false)
})

test('mixed-script pair ordering stays transitive and all groups stay contiguous', () => {
  const s = strategy('ar')
  const sdk = [item('z', '张三'), item('za', '张安'), item('n', '123'), item('a', 'Alice'), item('a2', 'Alice2'),
    item('a10', 'Alice10'), item('m', 'محمد'), item('hamza', 'أحمد'), item('e', 'Élodie'), item('greek', 'Αλέξης')]
  const sorted = values(project(s, sdk).items)
  const rank = new Map(sorted.map((x, i) => [x.accountId, i]))
  for (let a = 0; a < sdk.length; a++) {
    for (let b = a + 1; b < sdk.length; b++) {
      const pair = values(project(s, [sdk[b], sdk[a]]).items)
      assert.ok(rank.get(pair[0].accountId) < rank.get(pair[1].accountId))
    }
  }
  const snapshot = project(s, sdk)
  assert.equal(snapshot.rail.at(-1), '#')
  assert.equal(snapshot.rows.filter(row => row.startsSection).length, snapshot.rail.length)
  assert.equal(snapshot.sectionById.get('greek'), '#', 'unsupported scripts are not transliterated with Any-Latin')
})

test('sort work remains bounded by n log n while projection metadata stays linear', () => {
  const adapter = hostAdapter(), compare = adapter.compare
  let comparisons = 0
  adapter.compare = (...args) => { comparisons++; return compare(...args) }
  const count = 4096
  const sdk = Array.from({ length: count }, (_, i) => item(`${i}`, `Alice${(i * 1543) % count}`))
  const snapshot = project(strategy('zh', adapter), sdk)
  assert.equal(snapshot.items.length, count)
  assert.equal(snapshot.sectionById.size, count)
  assert.equal(snapshot.firstRowBySection.size, 1)
  assert.ok(comparisons < count * Math.log2(count) * 3, `unexpected comparison work: ${comparisons}`)
})

test('repeated native projections reuse bounded name conversion cache and rename refreshes its key', () => {
  const { strategy: s, calls } = nativeHarness()
  const sdk = [item('z', '张三'), item('a', 'Alice')]
  const initial = project(s, sdk)
  const initialTransforms = calls.transforms
  const initialNormalizations = calls.normalizations
  assert.equal(initialTransforms, 1)
  assert.equal(initialNormalizations, 2)
  const refreshed = project(s, sdk)
  assert.equal(calls.transforms, initialTransforms)
  assert.equal(calls.normalizations, initialNormalizations)
  assert.equal(refreshed.items[0], initial.items[0])
  sdk[0].name = 'Bob'
  const renamed = project(s, sdk)
  assert.equal(renamed.sectionById.get('z'), 'B')
  assert.equal(initial.sectionById.get('z'), '#')
  assert.equal(calls.transforms, initialTransforms + 1)
  assert.equal(calls.normalizations, initialNormalizations + 1)
  project(s, Array.from({ length: 8192 }, (_, i) => item(`cap${i}`, `CacheName${i}`)))
  const beforeEvictedName = calls.transforms
  project(s, [item('original', 'Alice')])
  assert.equal(calls.transforms, beforeEvictedName + 1, 'old Latin names are evicted from bounded cache')
})
