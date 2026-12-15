# JengaEdu Public Website Upgrade — 15 December 2026

## Updated
- Refined public navigation labels and kept school login and school registration prominent.
- Added a Parent Results call-to-action to the hero section.
- Added a dedicated parent-results section explaining school search, learner verification, published results and saving reports as PDF.
- Added TPAD/teacher assistant and AI teaching-resource feature cards.
- Added responsive styling for the parent section and mobile layout.
- Improved the Parent Results Portal with a home link, clearer privacy and verification guidance, keyboard selection of the first school search result, numeric-only phone verification input, a return-to-search action and a learner-specific print/PDF filename.

## Compatibility and data safety
- No Supabase URL, publishable key, RPC name, table, schema, learner record, mark, school record or assessment record was changed.
- Existing `list_public_result_schools` and `get_public_learner_results` RPC calls remain in use.
- Existing school workspace, application JavaScript, theme engine and theme stylesheets were not replaced.
- Parent PDF saving continues to use the device/browser print dialog; on Android, the parent selects **Save as PDF**.

## Deployment
Upload the updated files while preserving the repository's existing folder structure. The principal changed files are `index.html` and `portal.html`.
