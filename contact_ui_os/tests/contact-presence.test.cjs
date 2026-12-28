const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const test = require('node:test'), assert = require('node:assert/strict');
const ts = require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js');
const file = path.join(__dirname, '../src/main/ets/view/ContactPresence.ets');
const context = { exports: {} };
if (fs.existsSync(file)) {
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  }).outputText, context, { filename: file });
}
const { resolveContactOnline } = context.exports;
const status = (statusType, serverExtension, publishTime = 1, clientType = 16, accountId = 'friend') =>
  ({ accountId, statusType, serverExtension, publishTime, clientType });

test('exports a shared pure contact presence resolver', () => {
  assert.equal(typeof resolveContactOnline, 'function');
});
test('unknown accounts and empty IDs stay unknown rather than manufacturing presence', () => {
  assert.equal(resolveContactOnline([], 'friend'), undefined);
  assert.equal(resolveContactOnline([status(1)], 'other'), undefined);
  assert.equal(resolveContactOnline([status(1, undefined, 1, 16, '')], ''), undefined);
});
test('the server online array overrides custom and ordinary status types in both directions', () => {
  assert.equal(resolveContactOnline([status(10001, '{"online":[16]}')], 'friend'), true);
  assert.equal(resolveContactOnline([status(0, '{"online":[4,16]}')], 'friend'), true);
  assert.equal(resolveContactOnline([status(1, '{"online":[]}')], 'friend'), false);
  assert.equal(resolveContactOnline([status(10001, '{"online":[]}')], 'friend'), false);
});
test('invalid JSON, absent extension and non-array online fields fall back to that event status only', () => {
  for (const extension of [undefined, '', 'not JSON', '{', '{}', 'null', '1', '[]',
    '{"online":null}', '{"online":true}', '{"online":16}', '{"online":"[16]"}', '{"online":{}}']) {
    assert.equal(resolveContactOnline([status(1, extension)], 'friend'), true, extension);
    assert.equal(resolveContactOnline([status(0, extension)], 'friend'), false, extension);
    assert.equal(resolveContactOnline([status(10001, extension)], 'friend'), false, extension);
  }
});
test('latest publishTime chooses the account aggregate across devices regardless of array ordering', () => {
  const oldOnline = status(1, '{"online":[16]}', 10, 16);
  const newOffline = status(1, '{"online":[]}', 20, 4);
  for (const statuses of [[oldOnline, newOffline], [newOffline, oldOnline]]) {
    assert.equal(resolveContactOnline(statuses, 'friend'), false);
  }
  const newerOnline = status(10001, '{"online":[4]}', 30, 64);
  assert.equal(resolveContactOnline([newerOnline, oldOnline, newOffline], 'friend'), true);
});
test('a newer event without a valid aggregate never ORs older online client records', () => {
  assert.equal(resolveContactOnline([status(1, undefined, 10, 16), status(10001, '{', 20, 4)], 'friend'), false);
  assert.equal(resolveContactOnline([status(0, '{"online":[]}', 10, 16), status(1, undefined, 20, 4)], 'friend'), true);
});
test('other account timestamps do not affect selection and input records stay unchanged', () => {
  const statuses = Object.freeze([
    Object.freeze(status(1, '{"online":[16]}', 100, 16, 'other')),
    Object.freeze(status(0, undefined, 10))
  ]);
  assert.equal(resolveContactOnline(statuses, 'friend'), false);
  assert.equal(statuses[0].accountId, 'other');
  assert.equal(statuses[1].publishTime, 10);
});
test('equal timestamps consistently use the later cached record without merging endpoints', () => {
  assert.equal(resolveContactOnline([status(1, '{"online":[16]}'), status(1, '{"online":[]}')], 'friend'), false);
  assert.equal(resolveContactOnline([status(1, '{"online":[]}'), status(10001, '{"online":[4]}')], 'friend'), true);
});

// Exercise the page's real request lifecycle: State swallows subscription failures.
function presencePage(now) {
  const src = fs.readFileSync(path.join(__dirname, '../src/main/ets/pages/ContactPages.ets'), 'utf8');
  const fields = src.slice(src.indexOf('  private observedAccount:'), src.indexOf('  private friends:'));
  const methods = src.slice(src.indexOf('  resetPresence()'), src.indexOf('  private jump('));
  const env = { exports: {}, resolveContactOnline, Date: { now: () => now.value } };
  vm.runInNewContext(ts.transpileModule(`export class Page { state; ${fields} ${methods} }`, {
    compilerOptions: { module: 1, target: 9 }
  }).outputText, env);
  return new env.exports.Page();
}
test('unknown presence retries after cooldown without duplicate RPC during profile merges', async () => {
  const now = { value: 1000 }, p = presencePage(now);
  let finish, requests = 0;
  p.state = { currentAccountId: 'self', userStatuses: [], onObservePresence: () => {
    requests++; return new Promise(resolve => { finish = resolve; });
  }};
  p.observePresence('friend');
  p.observePresence('friend');
  assert.equal(requests, 1);
  now.value += 60000;
  p.observePresence('friend');
  assert.equal(requests, 1, 'an in-flight request must stay deduplicated');
  finish(); await new Promise(resolve => setImmediate(resolve));
  p.observePresence('friend');
  assert.equal(requests, 2, 'unknown state can recover after swallowed subscribe failure');
  finish(); await new Promise(resolve => setImmediate(resolve));
  p.observePresence('friend');
  assert.equal(requests, 2, 'a repeated callback stays throttled');
  now.value += 60000;
  p.state.userStatuses = [status(1)];
  p.observePresence('friend');
  assert.equal(requests, 2, 'a known aggregate needs no profile reload');
});
