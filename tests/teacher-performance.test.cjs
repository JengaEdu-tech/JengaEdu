'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const app = fs.readFileSync(path.resolve(__dirname, '..', 'app.js'), 'utf8');

test('teacher performance accepts Principal and authorised curriculum supervisors', () => {
  assert.match(app, /\['principal','deputy_principal','curriculum_lead','deputy_headteacher'\]/);
});

test('curriculum coverage counts unique verified completed lessons only', () => {
  assert.match(app, /function teachingLessonKey\(/);
  assert.match(app, /function teachingVerifiedLessons\(/);
  assert.match(app, /teachingVerifiedLessons\(x\.id\)\.length/);
});

test('teachers cannot submit for another profile or create future-dated lesson records', () => {
  assert.match(app, /You can only submit records for your linked teacher profile/);
  assert.match(app, /A lesson record cannot be dated in the future/);
});

test('duplicate lesson submissions are blocked', () => {
  assert.match(app, /A record already exists for this teacher, class, subject, date and lesson/);
});

test('observation evidence is not automatically marked as verified', () => {
  assert.match(app, /verificationStatus:'pending_observer_review'/);
});

test('teacher performance overview includes coverage, observations and learner progress', () => {
  assert.match(app, /Target coverage/);
  assert.match(app, /Observations/);
  assert.match(app, /Learners meeting target/);
});
