# JengaEdu V6 — Complete Upgrade Foundation

**Build date:** 15 December 2026  
**Upgrade type:** additive compatibility, accessibility, release validation and deployment hardening  
**Source:** JengaEdu V5 project supplied by the owner

## Preservation commitment

This V6 package keeps the existing application architecture and feature files in place. It does not replace `app.js`, rewrite the Supabase schema, reset school records, change authentication, alter fee prices, or overwrite existing school data. Existing modules and migrations remain in the project.

## Changes made in this package

1. Added `jengaedu-v6.css` and loaded it from `workspace.html`. It adds a strong keyboard focus indicator, reduced-motion support, safer wrapping for long school/user labels, mobile horizontal scrolling for wide tables, and print cleanup. It is presentation-only.
2. Corrected the TPAD workspace link from `./tpad/` to `./Tpad/`. The actual folder is capitalized `Tpad`; the old link failed on case-sensitive hosting such as GitHub Pages.
3. Added `tests/v6-integrity.test.cjs` to protect the V6 stylesheet wiring, core login/navigation entry points, and prevent a service-role credential marker from appearing in browser-delivered files.
4. Added `tools/validate-release.cjs`, a local read-only preflight that checks `app.js` syntax, runs Node regression tests and checks local HTML asset references.
5. Added this deployment and acceptance guide. Existing timetable tests continue to cover teacher, room, class and learner conflict detection, editable/versioned timetables and colourful print output.

## Validation performed on the supplied source

Run from the project root:

```bash
node --check app.js
node --test tests/*.test.cjs
node tools/validate-release.cjs
```

The release preflight is intended to run on a current Node.js release (Node 20 or later recommended). A passing preflight is not a substitute for testing in a browser or against the live Supabase project.

## Important existing limitations — not silently represented as fixed

- Most school workspace data is still held in a shared JSONB record. Role-gated access does not provide per-field or per-record least-privilege separation. A staged normalized-table migration and application data-access refactor are still required for strict teacher/bursar/admin separation.
- The repository includes an OR-Tools timetable solver Edge Function. Its hosting/runtime, environment variables, deployment and live end-to-end solver call must be verified in the target Supabase project before describing the solver as operational.
- M-Pesa STK initiation, callback delivery, billing and subscription state must be tested with the correct Safaricom sandbox/production credentials and signed callback flow. This ZIP does not prove that live payments are configured.
- AI question-paper, video, messaging, email and other provider integrations require provider credentials stored as server-side Supabase secrets. Never place provider secrets or the Supabase service-role key in browser files.
- Parent results and public sponsor/community features require privacy, consent, publication and RLS tests using non-production test records before launch.
- No browser-based acceptance tests, live database migration, production deployment or live payment verification were performed as part of this source-package upgrade.

## Safe deployment sequence

### 1. Back up first

- Download a backup of the current GitHub repository.
- In Supabase, take a database backup or export the relevant tables, including `school_state_shared`, memberships, staff roles, billing and certificate records.
- Keep the backup private. Do not commit learner data, exports, `.env` files or service-role credentials.

### 2. Review and deploy the source

- Extract this ZIP and upload the contents of `JengaEdu-main/` to the intended GitHub repository root, preserving folder names and capitalization.
- Commit the full project together; do not replace only `app.js` or only the stylesheets.
- Enable GitHub Pages from the correct branch/folder and wait for deployment to finish.
- Open the site in a private/incognito browser window and hard-refresh to avoid stale cached assets.

### 3. Supabase migration discipline

This V6 package intentionally introduces **no automatic database migration**. The supplied repository contains migrations from different upgrade stages and some parallel/overlapping filenames. Do not run every SQL file alphabetically or rerun the base schema blindly on production.

Before applying any pending SQL:

1. Compare the live Supabase schema with the migration history and the exact SQL file's prerequisites.
2. Confirm whether each migration has already been applied.
3. Apply only the required migration in a staging project first.
4. Verify existing staff role rows before applying restrictive role policies; missing role assignments can lock out legitimate staff.
5. Test school membership isolation and certificate issuance with dedicated test accounts.
6. Apply to production only after review and backup.

See `SECURITY.md`, `SUPABASE-SETUP.md`, `ROLES-AND-INVITATIONS-SETUP.md`, and the relevant feature-specific migration guide. The V6 release does not authorize or perform a production schema change.

### 4. Acceptance test checklist

- [ ] Existing administrator can sign in and reach the dashboard.
- [ ] Existing school selection/switching shows only the selected school's records.
- [ ] Teacher, headteacher, bursar and platform-admin accounts see only the actions intended for their role.
- [ ] Create, edit, refresh and reopen a test learner, teacher, attendance record, mark, fee payment and certificate.
- [ ] Verify report forms, class rankings, fee statements and certificates in print preview and Save as PDF.
- [ ] Generate timetables for ECDE, Primary, Junior and Senior Secondary; test cross-section teacher conflicts, rooms, learner groups, locks, editing and regeneration.
- [ ] Test the timetable solver Edge Function from the deployed application and inspect function logs.
- [ ] Test school onboarding, invitation acceptance, password recovery and account activation.
- [ ] Test M-Pesa in sandbox, including callback verification and duplicate callback handling, before production credentials are enabled.
- [ ] Test parent portal verification, consent, public result visibility and sponsor publication controls.
- [ ] Test the workspace on Android and desktop, keyboard-only navigation and reduced-motion settings.
- [ ] Confirm backup restoration in a non-production environment.

## Rollback

If the deployed source causes a regression, restore the previous GitHub commit or repository backup. Do not roll back database migrations by deleting tables or manually editing production records. Database rollback must use a reviewed reverse migration or restore procedure appropriate to the migration and backup.

## Release status

**Source-package changes and local automated checks:** completed.  
**Supabase deployment, live integrations, browser acceptance and production verification:** not performed; owner/operator action required.
