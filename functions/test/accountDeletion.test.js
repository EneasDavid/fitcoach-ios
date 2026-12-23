'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const d = require('../lib/accountDeletion');

test('only a sign-in from the last ten minutes may delete an account', () => {
  const now = 1_700_000_000_000;
  const at = (msAgo) => (now - msAgo) / 1000;
  assert.equal(d.isRecentSignIn(at(0), now), true);
  assert.equal(d.isRecentSignIn(at(d.RECENT_SIGN_IN_MS), now), true);
  assert.equal(d.isRecentSignIn(at(d.RECENT_SIGN_IN_MS + 1), now), false);
  assert.equal(d.isRecentSignIn(at(-3_600_000), now), false);                // from the future
  for (const bad of [undefined, null, NaN, '1700000000']) assert.equal(d.isRecentSignIn(bad, now), false);
});

test('a registration takes its reset code and the trainer\'s nickname with it; nothing else has dependents', () => {
  assert.deepEqual(d.dependents('registrations', 'reg-1', { trainerID: 't1' }), ['passwordResets/reg-1', 'trainers/t1/nicknames/reg-1']);
  assert.deepEqual(d.dependents('registrations', 'reg-1', {}), ['passwordResets/reg-1']);
  assert.deepEqual(d.dependents('plans', 'p1', { trainerID: 't1' }), []);
});

test('sent e-mails and unused tokens are found through the registration', () => {
  assert.deepEqual(d.leftovers('reg-1', { email: 'a@b.co' }).map((x) => [x.collection, x.value]), [['claimTokens', 'reg-1'], ['mail', 'a@b.co']]);
  assert.deepEqual(d.leftovers('reg-1', {}).map((x) => x.collection), ['claimTokens']);
});

test('the account document goes last among the student\'s own, and every path stays inside that student', () => {
  const paths = d.documents('s1');
  assert.equal(paths.at(-1), 'users/s1');
  assert.ok(paths.every((path) => path.endsWith('s1')));
});
