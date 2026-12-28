import test from 'node:test';
import assert from 'node:assert/strict';
import { canCopy, canForward, canReact, canRecall, toggleSelection } from '../src/main/ets/logic/MessagePolicy.ts';
test('copy is whole-text only; audio, cards and recalled content cannot copy', () => {
  assert.equal(canCopy(0, false), true);
  assert.equal(canCopy(2, false), false);
  assert.equal(canCopy(100, false), false);
  assert.equal(canCopy(0, true), false);
});
test('voice and call cannot forward; failed, system and recalled cannot react', () => {
  assert.equal(canForward(2, false, false), false);
  assert.equal(canForward(12, false, false), false);
  assert.equal(canForward(1, false, false), true);
  assert.equal(canForward(0, false, true), false);
  assert.equal(canReact(5, false, false), false);
  assert.equal(canReact(0, true, false), false);
  assert.equal(canReact(0, false, true), false);
});
test('recall is owned, sent and within the configured time window', () => {
  assert.equal(canRecall(true, false, false, 1000, 1200, 300), true);
  assert.equal(canRecall(false, false, false, 1000, 1200, 300), false);
  assert.equal(canRecall(true, false, false, 1000, 1301, 300), false);
});
test('selection toggles without mutation or duplicate IDs and obeys cap', () => {
  const selected = ['a'];
  assert.deepEqual(toggleSelection(selected, 'a', 2), []);
  assert.deepEqual(toggleSelection(selected, 'b', 2), ['a', 'b']);
  assert.deepEqual(toggleSelection(['a','b'], 'c', 2), ['a','b']);
  assert.deepEqual(selected, ['a']);
});
test('merged history accepts voice and call but stops at depth three', async () => {
  const { canMergeForward } = await import('../src/main/ets/logic/MessagePolicy.ts');
  assert.equal(canMergeForward(2, false, false, 0), true);
  assert.equal(canMergeForward(12, false, false, 0), true);
  assert.equal(canMergeForward(100, false, false, 2), true);
  assert.equal(canMergeForward(100, false, false, 3), false);
  assert.equal(canMergeForward(0, true, false, 0), false);
});
