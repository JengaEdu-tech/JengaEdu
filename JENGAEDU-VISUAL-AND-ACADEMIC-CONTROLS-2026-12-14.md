# JengaEdu Visual and Academic Controls Update — 14 December 2026

## Included
- Added five vivid colour palettes (Ocean, Sunrise, Berry, Lime and Cobalt). The interface rotates themes every three minutes. The floating theme control changes and locks/unlocks the rotation.
- Removed the Supabase connection configuration and manual sync controls from ordinary School Settings. School settings now explain that platform connection management is centralised for the platform creator.
- Added a live marks-entry completion percentage and progress bar for the selected class, subject and assessment.
- Added editable school grading bands (minimum, maximum, grade label and description), validation against overlapping bands, save, add-band and restore-default actions. The shared grade helper reads the school's configured grading bands.
- Updated workspace asset query versions so browsers fetch the new CSS and JavaScript.

## Important security note
Hiding connection controls in the school workspace is a user-interface restriction, not a substitute for server-side authorisation. Keep Supabase service-role credentials out of browser code and enforce creator-only administrative actions with Supabase Auth/RLS or secure Edge Functions.

## Deployment
Deploy the complete folder, not only the changed files, so existing modules and assets remain together. Test on a staging school first, especially marks entry, grading, reports and role permissions.
