# JengaEdu Academic Intelligence & Sponsor Board Upgrade

## Included
- Dedicated KJSEA, KPSEA and KCSE analysis workspace.
- Learner ranking from saved marks, with tied positions sharing a rank.
- Subject ranking by class mean, plus learner mark completeness and class mean summary.
- Marks CSV upload using `admission_number, learner_name, mark` after selecting the assessment, class and subject.
- KCSE mark entry accepts scores out of 100. The app deliberately does not assign KCSE letter grades until verified subject-specific KNEC boundaries for the examination year are supplied.
- Existing CBC competency scale remains the grade guide for the existing 0–50 assessments. Do not treat the app's legacy bands as an official KNEC grade table without confirming the applicable KNEC assessment circular.
- School sponsor/supporter register and a public community-board tab for verified sponsor acknowledgements.
- Updated responsive workspace palette using yellow, red, green, blue, white, black and pink.

## Supabase deployment
1. Back up the Supabase project.
2. Confirm the existing multi-school foundation is installed (`schools`, `school_memberships`, and `public.is_school_member(uuid)`).
3. Run `Supabase/migration/202612130001_assessment_sponsor_upgrade.sql` in the Supabase SQL Editor.
4. Deploy the updated GitHub files.
5. Add sponsor records in the school workspace. New records are private until verified.
6. A platform administrator verifies an acknowledgement only after checking the contribution and consent. Example:

```sql
update public.jengaedu_sponsor_board
set verified = true, updated_at = now()
where id = 'REPLACE-WITH-RECORD-UUID';
```

## Important grading and civic safeguards
- KJSEA/KPSEA competency descriptors and KCSE subject grade boundaries can change or depend on the examination year and subject. Confirm the official KNEC documentation before treating generated reports as official results. The system calculates and ranks uploaded marks; it does not claim to be KNEC-certified.
- Sponsor entries are factual acknowledgements, not endorsements. The portal intentionally does not run voting, candidate popularity rankings or campaign promotion for political aspirants. A supporter may only be listed when a genuine, documented contribution is confirmed and publication consent exists.
- Public sponsor rows are limited to `verified = true`; unverified records remain private.

## Validation
- `node --check app.js`
- Extracted public community-board JavaScript checked with `node --check`.
- Browser, Supabase migration, RLS, multi-school isolation, marks-import, print and mobile-device acceptance tests are still required before production use.
