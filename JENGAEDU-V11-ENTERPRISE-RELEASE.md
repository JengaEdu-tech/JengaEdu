# JengaEdu V11 — Enterprise Operations Upgrade

Prepared 28 December 2026.

## Included in this package

### Teacher Performance & Accountability repair
- Exposes the dynamically rendered Teacher Performance form, save, review, verification and print actions on `window`, so inline buttons can call them after the module is rendered.
- Adds Principal and Deputy Principal supervisor recognition while retaining existing supervisor roles.
- Removes fallback class/subject choices for ordinary teachers: their options come from active teaching assignments.
- Validates teacher ownership, assigned class and subject, prevents future-dated entries and blocks duplicate teacher/class/subject/date/lesson records.
- Counts unique verified completed lessons for curriculum target progress.
- Observation evidence is marked `pending_observer_review`, not automatically verified.
- Teacher overview now includes target coverage, observations and aggregate learner progress.

### Workspace search
- Corrects the module selector to search the actual `.nav` elements.
- Adds fee-payment search by learner, admission, reference/receipt and amount.

### School Command Centre
- Adds a dedicated command-centre page with clickable operational indicators and shortcuts.
- Surfaces pending teaching reviews, overdue library books, missing curriculum targets, missing timetable records, possible duplicate payment references, and school register gaps.
- Duplicate-payment checks are warnings only; no payments are automatically changed.
- Clearly labels estimated fee balances as estimates.

### Existing capabilities retained
The package retains the existing learner, staff, school-section, academic, fee, timetable, parent portal, teacher directory, library, sports, transport, messaging, sponsor, billing and Supabase workflows.

## Database changes
No new Supabase migration is required for these client-side repairs and dashboard additions. Existing migrations remain in the package and should only be applied if they have not already been run in the live project.

## Validation performed
- `node --check app.js` passed.
- All 30 automated Node tests passed, including 5 new V11 regression tests.
- Existing project file references were checked by the existing V10 test.

## Not claimed as completed or verified
This package does not by itself complete AI provider integration, live M-Pesa callback/reconciliation, procurement workflows, full normalization of the legacy JSONB school workspace, field-level least-privilege controls, automated backup restoration, or 100,000-school load testing. These require additional backend/provider configuration, schema design and staged acceptance tests. No live Supabase migration, deployment, payment, or production test was performed.
