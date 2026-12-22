# JengaEdu subscription access change — 22 December 2026

## New behaviour
- Registered, active school members can log in and use the school workspace regardless of subscription status or expiry.
- Non-payment does not hide modules, prevent data reads/writes, or block reports/printing.
- An unpaid or unconfirmed subscription shows a pulsing red heart reminder linking to Subscription & Payments.
- Paid schools do not see the unpaid reminder. The KSh 7,000 termly payment records, M-Pesa submission and owner verification workflow remain.
- School membership status, school status and row-level tenant isolation remain enforced. This is not a public or anonymous data-access bypass.

## Required Supabase deployment
Run `Supabase/migration/202612220001_subscription_nonblocking_school_access.sql` once in the Supabase SQL Editor. This updates the shared authorization function used by existing RLS policies.

## GitHub deployment
Commit the updated `app.js`, `workspace.html`, `accessibility-theme.css`, and the new migration file. Hard-refresh the website after deployment.

## Verification checklist
1. Sign in as a school admin whose subscription is expired/unpaid.
2. Confirm Dashboard loads and the red heart reminder appears.
3. Open Learners, Exams, Attendance, Fees, Reports, Library and Inventory; confirm each loads and saves normally.
4. Confirm one school's user cannot read or change another school's records.
5. Confirm a paid school has no unpaid reminder.
6. Confirm Subscription & Payments still displays the KSh 7,000 Send Money instructions and payment history.
