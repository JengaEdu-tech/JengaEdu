# JengaEdu Partnership Centre — deployment guide

## Included in this upgrade
- New responsive `partners.html` public partnership centre.
- Six partner pathways: financial, education development, technology, government/development, sports/talent and school enterprise.
- Partnership application form that stores submissions in Supabase as `pending`.
- Privacy-first RLS: public users can submit applications but cannot read, approve, edit or delete submissions.
- Clear approval, safeguarding, data privacy and advertising statements.
- Link from the main public website to the Partnership Centre.

## Deploy
1. Back up the existing repository and Supabase database.
2. In Supabase Dashboard → SQL Editor, run `Supabase/migration/202612180001_partner_centre.sql`.
3. Upload the new files `partners.html`, `partner-centre.css`, `partner-centre.js` and the migration to the same relative paths in the GitHub repository.
4. Publish the updated `index.html` and other changed files.
5. Open `https://YOUR-SITE/partners.html`, submit a test application, and confirm a pending row appears in Supabase Table Editor.

## Review applications
The public website deliberately has no application inbox or approval controls. Review submissions in Supabase SQL Editor using the `postgres` role:

```sql
select id, organisation_name, organisation_type, contact_person, email,
       phone, interest, proposal, status, created_at
from public.jengaedu_partner_applications
order by created_at desc;
```

Set status after checking the organisation and proposal:

```sql
update public.jengaedu_partner_applications
set status='under_review', reviewed_at=now()
where id='PASTE-APPLICATION-UUID';
```

Do not mark an organisation as a confirmed partner until due diligence and a written agreement are complete. Internal notes and application records must not be exposed publicly.

## Important limitations
- This release implements public partner enquiry intake, not a logged-in partner dashboard, online payments, campaign analytics or automated contract signing.
- Existing creator-only sponsor publishing remains unchanged.
- The form depends on the configured JengaEdu Supabase project and the migration above.
- The publishable/anon key is designed for browser use; never put a Supabase service-role key in website JavaScript.
- Add CAPTCHA/rate-limiting or an edge-function submission gateway before large-scale public promotion to reduce spam.
- Do not provide partners with learner or parent personal data. Any future analytics should be aggregated and privacy-reviewed.
- Political advertising, if separately offered, must be clearly labelled, non-partisan in access rules, legally reviewed and isolated from school/learner data.
