const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const root = path.resolve(__dirname, '../..');
const resources = path.join(root, 'chat_core_os/src/main/resources');

// CLDR selects the category; actual formatting/locale selection is also checked on device.
function members(locale, folder, count) {
  const file = path.join(resources, folder, 'element/plural.json');
  if (!fs.existsSync(file)) {
    const old = JSON.parse(fs.readFileSync(path.join(resources, folder, 'element/string.json'))).string;
    return old.find(item => item.name === 'os_member_count').value.replace('%s', String(count));
  }
  const entries = JSON.parse(fs.readFileSync(file)).plural.find(item => item.name === 'os_member_count').value;
  const category = new Intl.PluralRules(locale).select(count);
  return (entries.find(item => item.quantity === category) ?? entries.find(item => item.quantity === 'other'))
    .value.replace('%d', String(count));
}

test('English member count distinguishes one member from zero and multiple members', () => {
  for (const count of [0, 1, 2, 7, 11, 100, 101]) {
    assert.equal(members('en', 'base', count), `${count} ${count === 1 ? 'Member' : 'Members'}`);
  }
});

test('Arabic member count covers all six categories and preserves Latin digits', () => {
  for (const [count, expected] of [[0, 'لا أعضاء'], [1, 'عضو واحد'], [2, 'عضوان'],
    [3, '3 أعضاء'], [7, '7 أعضاء'], [10, '10 أعضاء'], [11, '11 عضوًا'],
    [99, '99 عضوًا'], [100, '100 عضو'], [102, '102 عضو'], [103, '103 أعضاء']]) {
    const text = members('ar', 'ar', count);
    assert.equal(text, expected);
    assert.doesNotMatch(text, /[٠-٩۰-۹]/);
  }
});

test('Chinese member count preserves the existing format', () => {
  for (const count of [0, 1, 2, 7, 100]) {
    assert.equal(members('zh-CN', 'zh_CN', count), `${count} 位成员`);
  }
});

test('group rows, member section and chat header use application-language formatting', () => {
  for (const file of ['contact_ui_os/src/main/ets/pages/TeamPages.ets',
    'contact_ui_os/src/main/ets/view/TeamWidgets.ets', 'message_ui_os/src/main/ets/pages/ChatPage.ets']) {
    const source = fs.readFileSync(path.join(root, file), 'utf8');
    assert.ok(/osMemberCount\(getContext\(this\)\.resourceManager, [^\n]+, this\.ui\.language\)/.test(source), file);
    assert.doesNotMatch(source, /app\.string\.os_(?:msg_members|member)_count/, file);
  }
});

test('native member formatter overrides the device locale and caches resources without caching text', () => {
  const vm = require('node:vm');
  const ts = require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
  const file = path.join(root, 'chat_core_os/src/main/ets/utils/OsMemberCount.ets');
  const context = { exports: {}, $r: name => ({ name }) };
  if (fs.existsSync(file)) {
    vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), {
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
    }).outputText, context);
  }
  const format = context.exports.osMemberCount;
  assert.equal(typeof format, 'function');
  let overrides = 0;
  const manager = {
    getOverrideConfiguration: () => ({ locale: 'zh-Hans' }),
    getOverrideResourceManager: configuration => {
      overrides++;
      return { getPluralStringValueSync: (resource, count) => {
        assert.equal(resource.name, 'app.plural.os_member_count');
        const folder = configuration.locale === 'ar' ? 'ar' : configuration.locale === 'zh-CN' ? 'zh_CN' : 'base';
        return members(configuration.locale, folder, count);
      } };
    }
  };
  assert.equal(format(manager, 1, 'en'), '1 Member');
  assert.equal(format(manager, 7, 'en'), '7 Members');
  assert.equal(overrides, 1);
  assert.equal(format(manager, 1, 'ar'), 'عضو واحد');
  assert.equal(format(manager, 2, 'ar'), 'عضوان');
  assert.equal(format(manager, 3, 'ar'), '3 أعضاء');
  assert.equal(overrides, 2);
  assert.equal(format(manager, 1, 'zh-CN'), '1 位成员');
  assert.equal(format(manager, 1, 'fr'), '1 Member');
  assert.equal(overrides, 4);
  assert.equal(format({ ...manager }, 1, 'en'), '1 Member');
  assert.equal(overrides, 5);
});
