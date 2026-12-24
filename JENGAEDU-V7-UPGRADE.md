# JengaEdu V7 — Competition-focused upgrade

Prepared: 24 December 2026

## Release intent

V7 improves the product experience while preserving the existing JengaEdu application and its Supabase integration. This is an additive source-code release, not a database replacement.

## Implemented in this ZIP

### 1. Competition-focused workspace presentation
- Added `jengaedu-v7.css`, linked only from `workspace.html`.
- Added a keyboard-accessible skip-to-content link.
- Refined dashboard cards, quick-action surfaces, spacing, typography, focus visibility, mobile layouts and reduced-motion handling.
- Uses a restrained navy/blue/gold visual language and Times New Roman/Georgia for dashboard section headings and key indicators while retaining the existing body typography.
- Existing print layouts are not globally restyled; the V7 dashboard-only indicator strip is hidden in print.

### 2. Dashboard decision indicators
The dashboard now derives three additional indicators from the existing local school workspace data:
- Fee collection progress, calculated from the current period's recorded payments and estimated expected fees.
- Learner-to-teacher ratio, calculated from current learner and teacher registers.
- Core register coverage, showing whether learner, teacher, examination and payment registers contain records.

These are indicative operational measures, not audited financial statements or staffing-compliance determinations. The fee expectation still uses the application's existing `feeFor()` logic.

### 3. Library issue validation
- A new book issue now requires an existing learner admission number.
- Admission matching is case-insensitive and whitespace-trimmed.
- Existing open-issue matching is case-insensitive.
- Return actions continue to find and return previously issued books, including records whose admission-number casing differs.

This change prevents issuing books to arbitrary or mistyped admission numbers. It does not delete or rewrite existing book issue history.

## Preserved

- Existing `app.js` application logic except the targeted library issue validation and dashboard additions.
- Existing Supabase project URL and browser publishable/anon key.
- Existing authentication and school membership flows.
- Existing school data and JSONB workspace structure.
- Existing reports, certificates, fees, subscriptions, sports, library inventory, parent portal and timetable modules.
- Existing SQL migrations and database schema files (unchanged).

## Important limitations — not represented as completed

This release does **not** claim that the platform is already proven for 100,000 schools. It does not perform the normalized relational-data migration, RLS redesign, database indexing, queue infrastructure, load test, penetration test, backup restore test, M-Pesa callback verification, or live email/SMS provider verification. Those changes require schema-specific review, a staging Supabase project, test accounts and a verified backup before production application.

No SQL migration is included or required for the V7 source changes in this ZIP.

## Local checks performed

- `node --check app.js`
- `node --test tests/timetable-v4.test.cjs`
- `node --test tests/v7-release.test.cjs`

These are source-level checks only. They do not establish browser acceptance, live Supabase connectivity, payment callback correctness or production readiness.

## Safe deployment instructions

1. Download a private backup of the current GitHub repository.
2. Take a Supabase backup and confirm that it can be restored in a non-production environment.
3. Extract this ZIP and upload the contents of `JengaEdu-main/` to the repository root, preserving all subfolders and file-name casing.
4. Commit the complete project. Do not replace only `app.js` or only `workspace.html`.
5. Deploy to a staging GitHub Pages site or a separate test repository first.
6. Sign in using an existing test staff account. Confirm the selected school name and existing learner, teacher, fee and examination records are still present.
7. Test dashboard navigation, fee calculations, all library issue/return flows, sports workflows, timetable generation, reports, certificates, parent publishing and mobile layouts.
8. If staging checks pass, deploy the same commit to the production GitHub Pages branch.
9. Hard-refresh the browser or open a private/incognito session to bypass cached styles and scripts.
10. Do not run SQL migrations as part of this V7 source update. Review future schema migrations separately against the live schema and migration history.

## Rollback

If a regression appears, restore the previous GitHub commit or repository backup. Since this V7 package does not alter the database schema, no database rollback is required for these source-only changes. Do not delete or manually alter school records as a rollback method.

## Release status

**Source changes and listed local checks:** completed.

**Supabase deployment, production deployment, live integrations, browser end-to-end testing, load testing and security certification:** not performed.
