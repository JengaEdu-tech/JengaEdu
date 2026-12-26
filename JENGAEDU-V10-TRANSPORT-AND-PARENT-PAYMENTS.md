# JengaEdu V10 — Transport, Trips & Parent Payments

This additive feature set introduces school trip planning, eligible learner targeting, vehicle assignment, trip publication to linked parents, optional phone GPS sharing, school payment instructions, parent M-Pesa reference submissions, staff verification, and printable receipts.

## Important payment behaviour

The current release implements the **manual M-Pesa verification route**. A parent pays using the school's configured Paybill, Till or payment phone number, then submits the M-Pesa transaction code and selects the responsible teacher/bursar. The submission remains `pending_verification` until an authorised bursar, accountant, headteacher or school administrator checks the transaction against the school's M-Pesa statement and confirms it. Only then is an official JengaEdu receipt generated. Verified school-fee payments are appended to the existing `school_state_shared.data.payments` ledger using the generated JengaEdu receipt number, while retaining the M-Pesa code separately, so the existing fee totals and statements can consume them. Trip payments are tracked against the trip and are not mixed into school fees.

This does **not** yet provide automatic Safaricom Daraja STK push or callback confirmation for school-specific paybills/tills. Do not advertise a payment as automatically verified until that provider integration has been configured, deployed and tested. The existing subscription Daraja credentials/functions are not reused for school fee collections.

## Features

- Draft/publish/unpublish school trips.
- Target one or more classes and/or individual learners.
- Places to visit, departure/return times, price, deadline and maximum learner count.
- Vehicle registration/capacity, driver contact and accompanying teachers.
- Manual journey status (scheduled/departed/returned).
- Optional GPS location sharing from the authorised staff device; the browser asks for location permission and stores only the coordinates explicitly shared.
- Parent portal trip visibility is restricted to linked learners who match the target classes/learner list.
- School-wide Paybill, Till and payment phone instructions.
- Parent fee/trip payment submissions with transaction code and selected responsible collector.
- Staff verification/rejection queue.
- Verified school-fee payments are posted to the existing fee ledger; trip payments remain separate.
- Parent can print/save a receipt after verification.

## Supabase deployment

1. Back up the Supabase project.
2. Apply `supabase/migrations/202612260001_transport_trips_parent_payments.sql` in the Supabase SQL Editor.
3. Confirm it completes successfully before deploying the front end.
4. Deploy the updated `workspace.html` and `app.js` with the rest of the JengaEdu project.
5. In the school workspace, open **Transport & Trips**, configure payment instructions, create a draft trip, review its targets and publish it.
6. Test with a designated parent account linked through the existing `school_portal_links` process.
7. Submit a test M-Pesa reference, verify it from the school-side queue, and check the fee ledger / receipt.

## Security and operational notes

- The migration is additive and does not delete or rewrite existing learner records, school records, memberships, authentication accounts or JSONB workspace data.
- Parents can submit payments only for learners linked to their authenticated portal account.
- A payment reference is unique per school and cannot be posted twice.
- The database, not the browser, enforces payment verification permissions and trip eligibility.
- A phone GPS location is only as current as the last explicit location share. It is not continuous vehicle tracking. Continuous live tracking requires a dedicated GPS device or a separately authorised background tracking application.
- The school must verify the M-Pesa code before accepting a manual submission. A screenshot or parent-entered code is not proof of settlement.
- No live Supabase migration, M-Pesa transaction, production deployment or live GPS session is claimed by this package.
