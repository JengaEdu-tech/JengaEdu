# JengaEdu paid-only subscription update

- Price: KSh 7,000 per school per academic term (three months).
- Payment method: manual Lipa na M-Pesa / Pochi la Biashara only.
- No free trial, no free test period, and no grace-period access.
- School submits its M-Pesa transaction code; platform owner verifies the actual receipt.
- Supabase generates a unique school-specific one-time activation code only after owner verification.
- New registrations and school approvals do not activate a subscription.
- Normal school access requires `status='active'` and `current_period_end > now()`.
- Billing remains available to school administrators/bursars while payment is outstanding.
- Existing learner, staff, school, assessment, attendance, fee and shared-state data are retained.

## Supabase deployment

Run the following SQL files in order, after backing up production and confirming the earlier multi-school/subscription migrations are installed:

1. `Supabase/migration/202612200001_manual_termly_subscription_owner_portal.sql`
2. `Supabase/migration/202612200002_no_free_trials_paid_only.sql`

The second migration updates existing trialing/past-due subscriptions to payment-required status, disables future trials, replaces the school lifecycle trigger, updates invoice creation and activation redemption, and enforces paid-current access in the database. Existing currently active paid terms remain active.

## Website and Edge Functions

Deploy the updated `app.js` and both `supabase/functions/send-parent-document/index.ts` and `supabase/functions/solve-timetable/index.ts`. No Daraja credentials or STK Push are required for manual payments.

## Verification checklist

1. Register a new school: its subscription must be `pending_approval`, with no trial dates.
2. Approve the school: it must remain payment-required.
3. Submit an M-Pesa code: it must remain pending until owner verification.
4. Verify the actual payment as platform owner: the system must issue a one-time activation code.
5. Redeem the code as that school's administrator/bursar: access is enabled for exactly the invoice's three-month period.
6. Try an invalid, reused, expired or other-school code: redemption must fail.
7. Test an expired subscription: normal school data and paid features must be blocked immediately; billing remains accessible.
8. Confirm existing learner/staff/marks/attendance/fee records remain present.
