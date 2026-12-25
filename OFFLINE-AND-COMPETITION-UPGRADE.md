# JengaEdu offline and competition reliability upgrade

## What this release changes

- Adds an IndexedDB-backed offline snapshot queue, keyed by school workspace. The browser keeps the latest pending school snapshot and its last known cloud baseline so it can merge locally made changes with newer cloud data after reconnection.
- Keeps localStorage as the fast startup cache and fallback when IndexedDB is blocked. The app reports when it is in offline, sync-pending, or device-only mode.
- Restores queued school changes after the next authenticated school-workspace load, including the case where the school has not yet created its first cloud state row.
- Retries queued synchronization after connectivity returns and after a school workspace loads.
- Makes sports competition creation, participant registration, and progression wait for the local queue write. Progression only prints a “synced” success message after cloud confirmation.
- Adds sports collections to the multi-school patch RPC allow-list and a database-side duplicate guard for a learner registered more than once for the same event, stage, and category.
- Updates the service worker so a missing optional CSS file cannot abort installation of the whole offline shell, and versions the cache to v2.

## Important boundaries

- This is a device-local offline queue, not a guarantee that a phone's storage can never be lost. Browser data can still be removed by clearing site data, uninstalling/resetting the browser, device failure, or storage pressure. Export regular backups.
- A teacher must first sign in and open the correct school workspace while online. Offline records remain on that device until the same account can reconnect and sync.
- Offline changes are not visible to other teachers or devices until the queue successfully syncs to Supabase.
- The app stores a latest pending snapshot per school rather than a permanent append-only event history. The current shared JSONB architecture is not a full event-sourced database.
- The SQL duplicate guard covers the competition participant key `(eventId, learnerId, stage, category)` when writes use the patch RPC. It does not replace a normalized relational competition schema.
- SMS, WhatsApp, Supabase authentication, remote reports, and other server-dependent features still require a connection.
- IndexedDB support and storage quotas vary by browser/device. If the browser blocks both IndexedDB and localStorage, the app cannot promise offline persistence.

## Required Supabase migration

Apply this migration **after** the existing multi-school migration `supabase/migrations/202611210001_v5_multischool_timetable.sql`:

`supabase/migrations/202612250001_offline_sports_record_patch.sql`

It replaces `public.apply_school_state_patch` with the same school-role authorization checks and adds support for `sportsEvents`, `sportsEntries`, `sportsBudgets`, and `sportsCertificates`. It also rejects duplicate participant registrations for the same competition/event stage and category.

Back up the Supabase database before applying the migration. Do not paste the SQL into `app.js`. Do not run the older `202611070004_concurrent_record_patch_saves.sql` after the newer multi-school migration; it contains legacy authorization assumptions.

## GitHub deployment

1. Download and back up the current GitHub repository.
2. Upload the changed `app.js` and `sw.js` to the repository root, replacing the old files.
3. Upload `OFFLINE-AND-COMPETITION-UPGRADE.md` and the new migration file at its exact path under `supabase/migrations/`.
4. Keep existing HTML, CSS, Supabase configuration, school data, and other migrations unchanged unless a separate tested release requires changes.
5. Deploy the site over HTTPS (GitHub Pages provides HTTPS when enabled).
6. Open the site online, sign in, select the correct school workspace, and wait for the workspace to finish loading. This installs the service worker and establishes the local cache.
7. Test with a non-critical test competition first. Create an event and add test participants while online; verify them from another authorized device.
8. On a test device, switch to airplane mode, create a separate test competition and add participants. Close and reopen the browser while still offline; confirm the records remain. Reconnect, wait for the sync-pending indicator to clear, and verify the records from a second authorized device.
9. Test a second school account and confirm it cannot see the first school's competitions or learners.

## Rollback

If the new client has a problem, restore the backed-up `app.js` and `sw.js` from GitHub. The SQL migration only extends the patch function; it does not delete school data. Do not roll back by deleting IndexedDB or clearing browser data while unsynced records remain.

## Release verification status

The JavaScript files pass Node syntax checks and the service-worker asset list was checked against the repository. A live browser offline test, live Supabase migration execution, multi-device sync test, and tenant-isolation test have not been run from this packaging environment. Complete those tests before using this release for high-stakes school records.
