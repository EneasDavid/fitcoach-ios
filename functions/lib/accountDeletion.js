'use strict';
// What "delete my account" erases. Pure data and decisions; index.js does the deleting. scripts/ci/lgpd_check.py reads COVERED to make
// sure every collection that holds personal data is here, so adding a collection without a way to erase it fails CI.

/** Older sign-ins must confirm the password again. */
const RECENT_SIGN_IN_MS = 10 * 60 * 1000;

/** `authTimeSeconds` is the token's `auth_time`: when the person last typed their password, not when the token was refreshed. */
function isRecentSignIn(authTimeSeconds, nowMs) {
  if (!Number.isFinite(authTimeSeconds)) return false;
  const age = nowMs - authTimeSeconds * 1000;
  return age >= -60_000 && age <= RECENT_SIGN_IN_MS;            // a minute of clock skew is fine, a token from the future isn't
}

/** Collections found by a field that names the student. */
const QUERIES = [
  { collection: 'plans', field: 'studentID' },
  { collection: 'trainerLinks', field: 'studentID' },
  { collection: 'registrations', field: 'studentID' },
  { collection: 'stravaStates', field: 'uid' },
];

/** Documents whose id depends on the one being deleted. */
function dependents(collection, id, data) {
  if (collection !== 'registrations') return [];
  const paths = [`passwordResets/${id}`];
  if (typeof data.trainerID === 'string' && data.trainerID) paths.push(`trainers/${data.trainerID}/nicknames/${id}`);
  return paths;
}

/** Short-lived records that point back at a registration: e-mails already sent to the student and unused first-access tokens. */
function leftovers(registrationId, data) {
  const found = [{ collection: 'claimTokens', field: 'registrationId', op: '==', value: registrationId }];
  if (typeof data.email === 'string' && data.email) found.push({ collection: 'mail', field: 'to', op: 'array-contains', value: data.email });
  return found;
}

/** Documents (with everything under them) keyed by the student's own id. */
const documents = (uid) => [`students/${uid}`, `stravaTokens/${uid}`, `rateLimits/places-${uid}`, `users/${uid}`];

const COVERED = ['students', 'stravaTokens', 'rateLimits', 'users', 'passwordResets', 'nicknames', 'claimTokens', 'mail', ...QUERIES.map((query) => query.collection)];

module.exports = { RECENT_SIGN_IN_MS, isRecentSignIn, QUERIES, dependents, leftovers, documents, COVERED };
