# JengaEdu Parent Results Portal Redesign — 28 December 2026

## What changed
- Reorganised the verified learner view into four clearly ordered parent destinations: examination results, school documents, approved leave-out permits, and attendance requests.
- Added compact section navigation and clearer document actions so parents can choose the exact item they want.
- Reduced the JengaEdu header mark and school-logo footprint; school logos in learner reports and leave-out slips are constrained to compact dimensions.
- Reworked the learner assessment report into a clean A4 portrait sheet with school identity, learner details, total/average/learning-area summary, marks table, teacher comment, signature areas and footer.
- Standardised report print margins and preserved table/header colours for print output. The report download now prints only the selected assessment report rather than other portal sections.
- Replaced large embedded document previews with a compact published-document list and individual Print / Save as PDF actions.
- Preserved existing Supabase RPC calls, learner verification, publication retrieval, leave-out permit retrieval and attendance permission submission.

## Data and compatibility notes
- The public results RPC provides the data used by the portal. The report therefore displays the fields returned by that endpoint and does not fabricate unavailable fields.
- School-generated published documents continue to print their original `document_html`, preserving the school management system's generated content.
- No database schema, marks, fees, learner records, access rules or Supabase configuration were changed.

## Validation
- JavaScript syntax checked with Node.js.
- HTML parsed successfully with Python's standard HTML parser.
- ZIP archive integrity checked after packaging.
- Final visual appearance and live Supabase behaviour still require testing in the deployed mobile and desktop browsers with a real published learner record.
