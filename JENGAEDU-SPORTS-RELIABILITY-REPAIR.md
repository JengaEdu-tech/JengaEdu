# JengaEdu Sports & Games reliability repair

## Repairs in this package

- Corrected the sports certificate form field IDs so the selected learner, event, award, date and citation are actually read by the certificate generator.
- Added an explicit learner placeholder and required selection.
- Changed competition and participant saves to await the save operation and report whether the cloud confirmed the write or the device is holding a pending offline copy.
- Avoided a second competing save when adding sports audit entries.
- Added a **Sync sports records** action to retry the current school's durable offline queue.
- Added a client fallback for older deployed `apply_school_state_patch` functions that reject sports collection keys. The fallback uses the existing compare-and-swap RPC and merges against the latest server copy; the sports-aware migration remains the preferred route.

## Files to upload to GitHub

Replace `app.js` with the version in this package. Add the migration file at:

`supabase/migrations/202612250002_sports_competition_reliability.sql`

Keep the existing project files and all other migrations. Do not replace the whole Supabase database or delete existing school data.

## Supabase migration

Apply the new SQL migration in the Supabase SQL Editor, or deploy it through the normal Supabase migration workflow. It re-installs the `apply_school_state_patch` function with support for `sportsEvents`, `sportsEntries`, `sportsBudgets`, and `sportsCertificates` while retaining the school-role check.

Do not run this migration against a different Supabase project from the one configured in the deployed JengaEdu website.

## Test before using with real learners

1. Back up the Supabase database and the current GitHub repository.
2. Deploy the updated `app.js` and apply the migration.
3. Sign in to a school account and open Sports & Games.
4. Create a test competition, add a test learner, then use **Sync sports records**.
5. Sign out and sign back in to the same school. Confirm the competition and participant remain visible.
6. Issue a test certificate. Confirm the learner can be selected and the certificate preview shows the correct learner.
7. Check the records from another authorised device before relying on them for official competition administration.

## Reliability notes

- A record labelled as queued is stored on that browser/device but is not yet confirmed by Supabase. Do not clear browser data or sign out from that device until it has synced or you have exported a backup.
- Offline queue recovery is tied to the same browser profile and school workspace. It is not a substitute for cloud backup.
- The package cannot confirm that the migration has been applied to your live Supabase project; that must be checked in Supabase after deployment.
