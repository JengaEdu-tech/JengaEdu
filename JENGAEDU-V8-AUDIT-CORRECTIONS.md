# JengaEdu V8 audit corrections — 24 December 2026

## Corrections in this package

1. Added the missing local release preflight and V8 release identification.
2. Added regression coverage for sports certificate issue/save/reprint and timetable behaviour.
3. Added a final additive Supabase migration that changes the shared RLS membership helper to check an authenticated active school membership and active school status, not subscription payment status. Existing school-level row isolation remains in place.
4. Updated the developer payment-review function so a verified M-Pesa receipt marks the invoice/payment ledger and current term as paid without creating an activation code.
5. Removed the school-facing activation-code redemption step. Payment remains optional and does not unlock or restrict modules.
6. Updated registration and billing wording to KSh 7,000 voluntary contribution by M-Pesa Send Money, with continued access for unpaid schools.
7. Corrected the referral page to KSh 1,500 on a referred school's first confirmed KSh 7,000 term payment, consistent with the existing referral reward migration.
8. Updated deployment guidance and added tests for non-blocking access and payment review.

## Local verification

Run `node tools/validate-release.cjs` from this directory. At packaging time, all 17 automated tests pass and all JavaScript/CJS files pass Node syntax checks.

## Still requires live acceptance testing

The source package cannot prove live Supabase RLS, owner-account authorization, actual M-Pesa receipt correctness, cross-school data isolation, two-device concurrency or browser print/PDF output. Apply the final migration only after backing up the live database, then perform the checklist in `NO-FREE-TRIALS-DEPLOYMENT.md`.
