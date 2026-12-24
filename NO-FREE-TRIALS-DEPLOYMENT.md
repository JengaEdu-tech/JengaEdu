# JengaEdu V8 subscription and access policy — supersedes earlier paid-only instructions

- Suggested support contribution: **KSh 7,000 per school per academic term (three months)**.
- Payment channel: M-Pesa **Send Money** to **0718134443**, recipient **Korir Shadrack Kipkemoi**.
- Do not use PayBill, Buy Goods or Pochi for this contribution.
- Contribution is voluntary for platform support. It is not an access fee or a school-account activation condition.
- Active school members can use all JengaEdu modules whether a contribution is unpaid, pending, rejected or expired.
- Unpaid/unconfirmed schools see the red heart reminder only. Existing school membership, active school status and row-level tenant isolation remain mandatory.
- School onboarding approval (if enabled for the school account) is separate from subscription payment.
- School administrators/bursars may submit M-Pesa transaction references. The developer verifies actual receipts in the owner dashboard; no activation code is generated or required.
- Existing school, learner, staff, assessment, attendance, fee, invoice and payment records are retained.

## Required Supabase migration order

Back up the production database first. Apply only migrations that are not already recorded as applied in Supabase. The current access policy intentionally supersedes the old paid-only migration.

1. Confirm the existing multi-school foundation, subscription billing and referral migrations are installed.
2. `supabase/migrations/202612190002_manual_subscription_mpesa.sql` — install the manual M-Pesa payment table/RPC if not already installed (requires the referral and subscription base tables).
3. `supabase/migrations/202612220001_termly_price_7000_send_money.sql` — set the current KSh 7,000 contribution amount.
4. `supabase/migrations/202612220002_platform_owner_full_dashboard.sql` — developer dashboard and reporting RPCs.
5. `supabase/migrations/202612220003_owner_manual_payment_review.sql` — developer review of M-Pesa references.
6. `supabase/migrations/202612240001_nonblocking_school_access_and_payment_review.sql` — **run last**. It removes subscription status from the shared RLS membership helper and removes activation-code issuance from payment review.

**Do not apply `202612200002_no_free_trials_paid_only.sql` to a new/current deployment.** It installs the old payment-gated access helper. If it was already applied, the final migration above replaces that helper and updates the school lifecycle trigger without deleting records. The `202612220004_subscription_email_otp_activation.sql` migration is legacy and is not required by the current school payment/access flow; if already applied, its unused objects can remain in place.

## Live acceptance tests (must be run in the deployed Supabase project)

1. Sign in as a school administrator for an active school with no subscription or an expired subscription. Dashboard and all school modules must load.
2. Confirm the red heart reminder appears for unpaid schools and disappears for a current paid term.
3. Sign in as a user from School A and verify School B's learners, fees, marks, staff, inventory and library records are not readable or writable.
4. Submit an M-Pesa reference as the school's administrator/bursar. Confirm it appears as pending in the developer dashboard.
5. As the developer, verify only after checking the actual M-Pesa statement. Confirm the payment ledger and invoice update, with no activation code prompt.
6. Reject a test payment and confirm the rejection note is visible.
7. Confirm a normal school member cannot call developer-only payment review or owner-dashboard RPCs.
8. Confirm school suspension still blocks the suspended school's members, even when a payment is recorded.
9. Use two separate devices/accounts to create and update records, then refresh and confirm persistence.
10. Test reports and sports certificates in a real browser print preview (A4 and PDF output).

A passing local test suite cannot substitute for these live tests. No live Supabase credentials or deployed browser session are included in this source ZIP.
