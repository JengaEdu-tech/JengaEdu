# JengaEdu V10 — Reliability-first premium release

Build date: 26 December 2026

## Release intent

V10 is a conservative, additive release. It retains the existing browser application, Supabase project configuration, authentication flow, JSONB school workspace, existing relational modules, SQL migration history, and current school data model. It does not reset school data or introduce a new database migration.

## Changes in this package

1. Restored the missing `tools/validate-release.cjs` local release gate referenced by the V9 notes. It checks required assets, JavaScript syntax, the existing Supabase project URL, the offline-first save path, retained security/library migrations, and the automated regression suite.
2. Added `jengaedu-v10-premium.css`, an additive responsive visual refinement for the authenticated workspace: consistent surfaces, clearer focus states, improved tables/forms, reduced-motion support, and print-safe card styling. Existing module markup and styles are retained.
3. Updated the workspace asset version and service-worker cache to V10. The new cache includes the V10 stylesheet so users do not remain stuck on an older visual shell.
4. Retained all existing Supabase migrations and Edge Functions. No new SQL migration is required for the V10 front-end refinement.
5. Retained the existing V9 regression tests and release history.

## Local validation

Run from the repository root with Node.js 20 or newer:

```bash
node tools/validate-release.cjs
```

The release gate runs JavaScript syntax checks and the Node test suite. A successful local check is not proof of live database access, production security, payment callback operation, PDF output on every browser, or capacity for 100,000 schools.

## Deployment instructions

1. Back up the GitHub repository and take a verified Supabase database backup before deployment.
2. Deploy the complete contents of this ZIP to the existing GitHub repository, preserving the repository root and existing hosting configuration. Do not create a new Supabase project and do not replace the existing project URL or publishable key.
3. Do not run `supabase-schema.sql` again on an established production database. V10 introduces no database migration. If the live environment has not yet received the V9 prerequisite migrations, review `JENGAEDU-V9-RELIABILITY-REPAIR.md` and apply only the migrations confirmed missing after backup.
4. Enable or retain the existing GitHub Pages / hosting workflow and wait for its build to complete.
5. Open the deployed site, hard-refresh, sign in with an existing authorised account, and verify that the expected school workspace loads. The service-worker cache name has changed to `jengaedu-shell-v10`.
6. In a designated test school, verify learner lookup, marks, attendance, fees, reports, certificates, timetable, sports, library issue/return, parent publication, backup/export and school switching. Test with at least two authorised staff accounts to check concurrent edits.
7. Confirm the Supabase project URL shown in `app.js` matches the project already used by the school. Never place a service-role key in browser code.

## Rollback

If the new styling causes a visual issue, remove the V10 stylesheet link from `workspace.html` and redeploy. If an application regression occurs, restore the previous Git commit and redeploy. Do not roll back or delete database records to address a front-end issue. The V10 cache is isolated under its own cache name and old JengaEdu shell caches are retired by the service worker on activation.

## Not claimed / production checks outstanding

This ZIP has been prepared and locally tested only. It has not been deployed. The live Supabase project, existing user logins, database policies, Edge Functions, email/SMS/WhatsApp, M-Pesa callbacks, parent accounts, multi-device behaviour, PDF printing, backup restoration, and 100,000-school performance have not been verified. Scale readiness requires realistic load testing and operational monitoring before making that capacity claim.


## V10.1 — Transport, Trips & Parent Payments (26 December 2026)

- Added school trip planning with class and individual learner targeting.
- Added vehicle/driver details, journey status and opt-in device GPS location sharing.
- Added parent portal trip publication and payment submissions.
- Added school Paybill, Till and payment phone instructions.
- Added parent school-fee and trip payment submission with selected responsible collector.
- Added staff verification queue and printable receipts.
- Verified school-fee payments post to the existing JSONB fee ledger; trip payments remain separately tracked.
- Added additive Supabase migration `supabase/migrations/202612260001_transport_trips_parent_payments.sql`.
- Manual M-Pesa reference verification is implemented; school-specific automatic Daraja STK/callback integration is not included in this release.
