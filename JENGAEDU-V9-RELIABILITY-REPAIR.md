# JengaEdu V9 — Functional Reliability Repair

## What changed in this release

1. **Library and inventory writes now await persistence.** Book registration, purchases, class/stream inventory, book issue/return, stationery registration and stationery issue all await `save()` before closing the form and reporting the result.
2. **Save feedback is honest.** If cloud confirmation is unavailable, the interface identifies the operation as locally saved / queued for sync or not confirmed. It no longer presents an unconfirmed cloud write as a completed cloud save.
3. **Library validation improved.** Duplicate book titles are checked case-insensitively; quantities must be whole non-negative values; purchase values must be finite; book issue checks stock and duplicate active loans; issue and return events are written to the inventory transaction ledger.
4. **Leaving-certificate library clearance.** The browser blocks certificate issue while the learner has any outstanding book. The new Supabase migration independently enforces the same rule in `issue_leaving_certificate`, so a modified browser cannot bypass the check.
5. **Sports parent publishing.** Sports & Games now includes a publish action for manually selected advancing learners. Each learner's progression is published to that learner's linked parent record as a `games_results` publication, rather than exposing a school-wide participant list to every parent. Existing parent publishing controls can unpublish the item.
6. **Offline cache invalidation.** The service worker cache key is bumped to `jengaedu-shell-v9` so browsers do not continue serving the older cached application shell.
7. **Release validation.** Added `tools/validate-release.cjs` and regression tests for the new library, certificate-clearance and sports-publication behaviour.

## Deployment steps

1. Back up the GitHub repository and the live Supabase database before deployment.
2. Upload the complete V9 project files to the existing GitHub repository. Do not delete the existing school data or replace the Supabase project.
3. In Supabase SQL Editor, apply:
   - `supabase/migrations/202612250004_library_clearance_for_leaving_certificates.sql`
4. Confirm the previously required migrations are already applied, especially:
   - `202612240002_harden_school_state_tenant_rls.sql`
   - `202612250001_offline_sports_record_patch.sql`
   - `202612250002_sports_competition_reliability.sql`
   - `202612250003_concurrent_record_conflict_protection.sql`
   - the parent portal publishing migration used by the current deployment.
5. Deploy the static application using the existing hosting workflow and wait for the new build to finish.
6. On Android, close the old JengaEdu tab/app, reopen the website, sign out/in if required, and verify the status banner reports the current connection. The V9 service-worker cache key will cause the old shell cache to be retired.
7. Run the acceptance checks below in a test school before using the changes for official records.

## Local validation

Run from the project root:

```bash
node tools/validate-release.cjs
```

At packaging time this release passes JavaScript syntax checks and all 19 automated tests.

## Acceptance checks still required in the live environment

- Register a test book, refresh, sign in on a second authorised device and confirm the book appears.
- Purchase copies, issue a book, verify stock decreases, return it and verify stock increases.
- Issue stationery and confirm the transaction ledger.
- Try to issue a leaving certificate while a learner has an outstanding book; it must be blocked. Return the book and retry.
- Select a test sports learner to advance, publish sports results, and confirm only that learner's linked parent can see the notice. Unpublish it from Parent Portal Publishing and confirm it disappears.
- Test school-to-school data isolation and simultaneous staff editing.
- Verify the Supabase migration was applied to the same project used by the deployed website.

## Important limits

This ZIP has been checked locally. It has not been deployed to the user's hosting provider and cannot verify the live Supabase project, live parent accounts, RLS policies, real-world M-Pesa transactions, browser PDF output or actual multi-device concurrency. Those require the deployment and acceptance checks above. No existing learner or school records are intentionally deleted or reset by these changes.
