# JengaEdu Offline & Competition Records Upgrade

## What changed
- Added a service worker that caches the JengaEdu workspace shell and local styles for repeat visits.
- Added an online/offline status strip in the school workspace.
- Local-first save behaviour: school data is committed to the browser before a cloud request is attempted. A failed/offline cloud save is marked pending and retried after connectivity returns.
- Competition records now include stable record IDs, timestamps, version metadata and school association where available.
- Competition creation and participant entry changes are added to the audit log. Duplicate learner entries for the same event, stage and discipline are prevented.
- Existing school data structure and existing sports tables are retained; no migration is required for these additive JSON fields.

## Important operating limits
- Offline access works only after the school has opened the workspace online at least once on that device and browser, and the service worker has installed.
- The browser must retain its site data. Clearing browser storage, using private browsing, changing devices, or device failure can remove local-only changes.
- Offline changes are local to that device until they sync. Do not use one offline device as a shared multi-user database. Reconnect regularly and confirm the online status before moving to another device.
- The shell cache cannot make third-party services (Supabase authentication, cloud reports, external charts/PDF libraries, SMS/WhatsApp) available without internet. Existing authenticated sessions and browser policy affect offline access.
- For production-grade offline multi-device conflict resolution, move the local data layer to IndexedDB with an explicit durable outbox and server-side per-record conflict resolution. This release keeps the existing localStorage data model to avoid risking existing school records.

## Deployment
1. Upload all updated files and `sw.js` plus `manifest.webmanifest` to the same GitHub Pages project root as `workspace.html` and `app.js`.
2. Deploy over HTTPS (GitHub Pages provides HTTPS).
3. Open the school workspace while online and wait for the service worker to install. Reload once.
4. Test using browser DevTools > Network > Offline only with a test school/device. Create a test competition and add test learners; confirm the offline banner and local record persistence after reload.
5. Restore internet and verify the banner returns online and pending changes sync. Check the competition and entries from a second authorised device before relying on them.
6. Download a school backup before major upgrades or device changes.

## Competition record safety
- Do not delete or reset the school's browser storage during an offline period.
- Confirm cloud sync on a second authorised device before treating the cloud copy as the final official record.
- Ensure Supabase RLS and school tenant isolation migrations are deployed. Client-side metadata is not a security boundary; the database policies remain authoritative.
