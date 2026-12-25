const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const app = fs.readFileSync(path.join(__dirname, '..', 'app.js'), 'utf8');
const migration = fs.readFileSync(path.join(__dirname, '..', 'supabase/migrations/202612250002_sports_competition_reliability.sql'), 'utf8');

test('sports certificate learner selector uses the field ID expected by v()', () => {
  assert.match(app, /<select id="f_sc_learner" required>/);
  assert.match(app, /Choose a learner…/);
  assert.match(app, /String\(x\.id\)===String\(v\("sc_learner"\)\)/);
});

test('sports certificate form fields all use the f_ prefix', () => {
  for (const id of ['sc_event', 'sc_award', 'sc_discipline', 'sc_citation', 'sc_date', 'sc_signatory', 'sc_games_teacher']) {
    assert.ok(app.includes(`id="f_${id}"`), `missing field f_${id}`);
  }
});

test('competition and participant writes await the shared save operation', () => {
  assert.match(app, /async function saveSportsEvent\([\s\S]*?await save\(\)/);
  assert.match(app, /async function saveSportsEntries\(eventId\)[\s\S]*?await save\(\)/);
});

test('older RPC rejection for sports collection keys triggers safe CAS fallback', () => {
  assert.match(app, /unsupported record collection/i);
  assert.match(app, /save_school_state_shared_cas/);
});

test('sports-aware SQL patch permits all four sports collections', () => {
  for (const key of ['sportsEvents', 'sportsEntries', 'sportsBudgets', 'sportsCertificates']) {
    assert.ok(migration.includes(key), `migration does not include ${key}`);
  }
  assert.match(migration, /has_school_role/);
});

test('sports screen exposes a manual sync action', () => {
  assert.match(app, /function sportsSyncNow\(/);
  assert.match(app, /onclick="sportsSyncNow\(\)"/);
});
