const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
const sourcePath = path.join(__dirname, '../src/main/ets/utils/OsDisplay.ets');
const source = fs.readFileSync(sourcePath, 'utf8');
const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
const context = { exports: {}, Date, Number, Math,
  require: id => {
    assert.equal(id, '@kit.LocalizationKit');
    return { intl: { DateTimeFormat: Intl.DateTimeFormat, RelativeTimeFormat: Intl.RelativeTimeFormat } };
  } };
vm.runInNewContext(compiled.outputText, context, { filename: sourcePath });
const { avatarInitials, avatarColorIndex, formatConversationTime } = context.exports;
assert.equal(avatarInitials('Emma Wilson', 'emma'), 'on');
assert.equal(avatarInitials('', 'account_42'), '42');
assert.equal(avatarInitials(undefined, 'account_42'), '42');
assert.equal(avatarInitials('محمد', 'user'), 'مد');
assert.equal(avatarInitials('李', 'user'), '李');
assert.equal(avatarInitials('', ''), '');
assert.equal(avatarInitials('A😀B', 'user'), '😀B');
assert.equal(avatarInitials('A𠮷李', 'user'), '𠮷李');
assert.equal(avatarInitials('A😀😃', 'user'), '😀😃');
assert.equal(avatarInitials('', 'id😀B'), '😀B');
const index = avatarColorIndex('sample-account', 10);
assert.equal(index, avatarColorIndex('sample-account', 10));
assert.ok(index >= 0 && index < 10);
assert.equal(avatarColorIndex('', 10), 0);
assert.equal(avatarColorIndex('a', 0), 0);
const now = new Date(2026, 11, 1, 18, 0).getTime();
assert.equal(formatConversationTime(new Date(2026, 11, 1, 9, 5).getTime(), now, 'zh-CN'), '09:05');
assert.equal(formatConversationTime(new Date(2026, 10, 30, 13, 7).getTime(), now, 'zh-CN'), '11-30 13:07');
assert.equal(formatConversationTime(new Date(2025, 5, 15, 13, 7).getTime(), now, 'zh-CN'), '2025-6-15');
assert.equal(formatConversationTime(0, now), '');
assert.equal(formatConversationTime(NaN, now), '');
assert.equal(formatConversationTime(Infinity, now), '');
console.log('PASS: 16 display assertions (avatar, deterministic color, date boundaries)');

const test = require('node:test');
test('English conversation dates are compact and depend on the app language, not the device locale', () => {
  assert.equal(formatConversationTime(new Date(2026, 11, 1, 9, 5).getTime(), now), '09:05');
  assert.equal(formatConversationTime(new Date(2026, 9, 12, 13, 7).getTime(), now, 'en'), 'Oct 12');
  assert.equal(formatConversationTime(new Date(2024, 9, 12, 13, 7).getTime(), now, 'en'), '2024 Oct 12');
  assert.equal(formatConversationTime(new Date(2026, 9, 12).getTime(), now, 'fr'), 'Oct 12');
  const nextYear = new Date(2027, 0, 1, 0, 1).getTime();
  assert.equal(formatConversationTime(new Date(2026, 11, 31, 23, 59).getTime(), nextYear, 'en'), 'Yesterday');
  assert.equal(formatConversationTime(new Date(2026, 11, 30, 23, 59).getTime(), nextYear, 'en'), '2026 Dec 30');
  const midnight = new Date(2026, 11, 2, 0, 1).getTime();
  assert.equal(formatConversationTime(new Date(2026, 11, 1, 23, 59).getTime(), midnight, 'en'), 'Yesterday');
});
test('Arabic dates use day before the Gregorian month and Latin digits for all twelve months', () => {
  const months = ['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'];
  months.forEach((month, index) => {
    const text = formatConversationTime(new Date(2026, index, 12, 13, 7).getTime(), now, 'ar');
    assert.equal(text, `12 ${month}`);
    assert.doesNotMatch(text, /[٠-٩۰-۹]/);
  });
  assert.equal(formatConversationTime(new Date(2024, 9, 12, 13, 7).getTime(), now, 'ar'), '12 أكتوبر 2024');
  assert.equal(formatConversationTime(new Date(2026, 11, 1, 9, 5).getTime(), now, 'ar'), '09:05');
  assert.equal(formatConversationTime(new Date(2026, 10, 30, 13, 7).getTime(), now, 'ar'), 'أمس');
});
test('Yesterday follows local calendar days across leap day and DST without changing the Chinese policy', () => {
  const cases = [
    [new Date(2024, 1, 29, 0, 1), new Date(2024, 2, 1, 0, 30)],
    [new Date(2026, 2, 8, 0, 1), new Date(2026, 2, 9, 0, 30)],
    [new Date(2026, 10, 1, 0, 1), new Date(2026, 10, 2, 0, 30)]
  ];
  cases.forEach(([date, today]) => {
    assert.equal(formatConversationTime(date.getTime(), today.getTime(), 'en'), 'Yesterday');
    assert.equal(formatConversationTime(date.getTime(), today.getTime(), 'ar'), 'أمس');
  });
  const yesterday = new Date(2026, 10, 30, 13, 7).getTime();
  assert.equal(formatConversationTime(yesterday, now, 'zh-CN'), '11-30 13:07');
  assert.equal(context.exports.formatChatTimestamp(yesterday, now, 'en'), 'Yesterday 13:07');
  assert.equal(context.exports.formatChatTimestamp(yesterday, now, 'ar'), 'أمس 13:07');
  assert.equal(context.exports.formatCalendarDate(yesterday, 'en', now, true), '2026 Nov 30');
});
test('absolute dates, month groups and detailed message times preserve their different display roles', () => {
  const { formatCalendarDate, formatCalendarMonth, formatChatTimestamp, formatMonthName } = context.exports;
  const timestamp = new Date(2026, 9, 12, 13, 7).getTime();
  assert.equal(formatCalendarDate(timestamp, 'en', now), 'Oct 12');
  assert.equal(formatCalendarDate(timestamp, 'en', now, true), '2026 Oct 12');
  assert.equal(formatCalendarDate(timestamp, 'ar', now, true), '12 أكتوبر 2026');
  assert.equal(formatCalendarDate(timestamp, 'zh-CN', now), '2026-10-12');
  assert.equal(formatCalendarMonth(timestamp, 'en'), 'Oct 2026');
  assert.equal(formatCalendarMonth(timestamp, 'ar'), 'أكتوبر 2026');
  assert.equal(formatCalendarMonth(timestamp, 'zh-CN'), '2026 / 10');
  assert.equal(formatMonthName(timestamp, 'en', now), 'October');
  assert.equal(formatMonthName(timestamp, 'ar', now), 'أكتوبر');
  assert.equal(formatMonthName(timestamp, 'zh-CN', now), '10月');
  assert.equal(formatMonthName(new Date(2025, 9, 12).getTime(), 'en', now), 'October 2025');
  assert.equal(formatMonthName(new Date(2025, 9, 12).getTime(), 'zh-CN', now), '2025年10月');
  assert.equal(formatChatTimestamp(timestamp, now, 'en'), 'Oct 12 13:07');
  assert.equal(formatChatTimestamp(timestamp, now, 'ar'), '12 أكتوبر 13:07');
  assert.equal(formatChatTimestamp(timestamp, now, 'zh-CN'), '10-12 13:07');
  assert.equal(formatChatTimestamp(new Date(2024, 9, 12, 13, 7).getTime(), now, 'zh-CN'), '2024-10-12 13:07');
  for (const bad of [0, -1, NaN, Infinity, 9e20]) {
    assert.equal(formatConversationTime(bad, now, 'ar'), '');
    assert.equal(formatCalendarDate(bad, 'en', now), '');
    assert.equal(formatCalendarMonth(bad, 'ar'), '');
    assert.equal(formatChatTimestamp(bad, now, 'en'), '');
  }
});
