# JengaEdu Duty Roster Enhancement

- Corrected multi-week rotation so virtual duty counts are updated after each week's assignments.
- Validates dates, week count, teachers-per-week and eligible staff before generation.
- Prevents duplicate teacher assignments within a week.
- Uses local calendar dates to avoid UTC date shifts.
- Separates headteacher approval from publication to the Parents Website.
- Parent publication now requires an approved roster (legacy Published records remain compatible).
- Normalizes role casing for roster permissions.

This package contains source changes only. Deploy to a staging copy and verify with the school's own Supabase workspace before production use.


## Save reliability correction
- Duty roster generation and headteacher approval now verify whether the record reached the local browser snapshot before rolling back.
- If cloud synchronisation is unavailable but the local snapshot contains the roster, the roster is retained and the interface reports that cloud synchronisation is pending.
- A roster is removed only when local persistence cannot be verified.
- This is a client-side reliability improvement; cloud persistence still depends on the configured Supabase connection, permissions and schema.

## Supabase save reliability repair (2027-01-01)
- Added a forward Supabase migration that allows `dutyRosters` in the shared-state patch RPC for conflict checks, deletes and upserts.
- Added `dutyEligibility` and `dutySettings` to the RPC's supported settings-object allowlist.
- Preserves existing school-role authorization, tenant isolation, transaction locking and optimistic conflict detection.
- Apply `supabase/migrations/202701010002_duty_roster_save_reliability.sql` in the Supabase SQL Editor (or through the normal migration runner). The browser can then save duty roster changes to `school_state_shared`.


## Full-term weekly rotation and staff classification (2027-01-01)
- Duty weeks are normalized to complete Monday–Sunday periods, regardless of the selected date.
- Generates up to 52 weeks. If `db.settings.termStartDate`/`termEndDate` (or `termStart`/`termEnd`) are configured, generation covers every week in the configured term from its first Monday through the final week; otherwise the selected week count is used (default 13).
- Assignment selection balances overall duty counts and avoids assigning the same teacher in consecutive weeks where possible; it also prefers gender and school-section diversity within each weekly team.
- Teacher eligibility table includes gender and school section. Assignment records store `gender` and `schoolSection` snapshots, and roster preview/print/parent publication include those columns.
