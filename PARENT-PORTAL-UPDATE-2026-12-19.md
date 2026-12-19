# JengaEdu parent portal update — 19 December 2026

- Parent lookup no longer asks for a parent/guardian phone number or phone OTP.
- Lookup uses the selected active school, learner admission number and learner full name.
- The public results function continues to return only assessments explicitly published to parents.
- Portal reports carry the `e-jengaeduportal` provenance watermark and portal-download footer.
- The report payload now includes the school logo, learner photo, teacher/headteacher signature images and displayed signatory names where those are configured.
- Existing school records and stored parent phone numbers are not modified.

## Deployment

Run `supabase/migrations/202612190001_remove_parent_phone_verification.sql` in the Supabase SQL Editor, then deploy the updated portal and project files.

## Important

This update removes one identity check. Anyone who knows a learner's school, admission number and full name may be able to retrieve results that the school has published to parents. Keep admission numbers private and consider server-side rate limiting/CAPTCHA.

The portal report uses the available published assessment data and the school's configured logo/signature assets. It does not yet reuse the complete in-app report renderer, so layout elements such as class position, pathway analysis and trend graphics may differ from the staff-generated report. Those require a shared report-rendering module and a fuller public report data contract.
