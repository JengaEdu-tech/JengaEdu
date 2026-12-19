# Parent portal phone verification removal

## Changes
- Removed the parent/guardian phone last-four input from `portal.html`.
- Public results lookup now submits school ID, learner admission number and learner full name only.
- Removed phone matching from the public results RPC while retaining active-school checks and the requirement that results be published to parents.
- Existing parent phone numbers remain in school records; this change does not delete or modify them.

## Required Supabase step
Run `supabase/migrations/202612190001_remove_parent_phone_verification.sql` in the Supabase SQL Editor before deploying the updated portal. This drops the old four-argument RPC and creates the three-argument version used by the new portal.

## Security note
Because phone verification is removed, anyone who knows a learner's school, admission number and full name may be able to retrieve published results. Share admission numbers carefully. Consider adding rate limiting or CAPTCHA at the edge/proxy layer if public abuse becomes a concern. Only assessments marked `publishToParents = true` are returned.
