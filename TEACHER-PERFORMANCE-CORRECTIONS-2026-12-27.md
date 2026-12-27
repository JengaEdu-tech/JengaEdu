# Teacher Performance & Curriculum Coverage corrections — 27 December 2026

- Added Principal and deputy-principal role recognition to supervisor access while retaining the legacy deputy-headteacher role for compatibility.
- Restricted teacher class and subject options to their actual teaching assignments; an unassigned teacher no longer receives a fallback class or all subjects.
- Prevented teachers from submitting records against another teacher profile.
- Blocked future-dated lesson records and duplicate lesson submissions for the same teacher, class, subject, date, lesson and target.
- Changed curriculum coverage to count unique, verified, completed lessons only; partial, returned and pending records do not increase coverage.
- Expanded the teacher accountability overview to show target coverage, lesson observations and aggregate learner progress alongside verification rate.
- Formal lesson observation evidence is now marked for observer review rather than automatically labelled verified.
- Added an update action for teacher support-plan status.
- Corrected the local-reference test to ignore runtime-generated image references assembled through safe() concatenation.

## Validation
- `node --check` passed for all JavaScript files.
- `node --test tests/*.test.cjs`: 25 tests passed, 0 failed.
- Live Supabase transactions, deployed RLS policies and multi-school production isolation were not tested by this local ZIP audit.
