# JengaEdu Parent Portal Publishing Upgrade

## Included
- Added a school-controlled publication register for fee updates, official fee structures, fee statements, leaving certificates, games/sports progression, examination reports, school activities and notices.
- Every item is saved as a draft and can be published or unpublished without deleting the original record.
- Added parent requests for leaving certificates and fee statements. Requests are tied to an authenticated parent-to-learner link and are visible to authorised school staff in the publishing page.
- Parent portal now displays only published items relevant to the linked learner or all linked parents.
- Published document HTML is displayed in a sandboxed iframe and can be printed/saved as PDF.
- Added a shortcut to load the existing JengaEdu official fee structure HTML, retaining its existing report layout and signature block.

## Supabase
Apply `supabase/migrations/202612190001_parent_portal_publishing.sql` in the Supabase SQL Editor.
This migration is additive. It does not alter existing learner, finance, certificate, sports or report records.

## Important
- The portal only exposes content after a school staff member publishes it.
- The school must still create/approve the underlying certificate, fee statement or report using its existing JengaEdu workflow, then attach the generated printable HTML snapshot to the publication.
- Notifications are surfaced in the school's Parent Portal Publishing request inbox. Email/SMS delivery is not claimed by this upgrade.
- Existing records and print functions remain in place; this patch does not deploy the migration to the live Supabase project.
