# JengaEdu Website, Library and Sports Upgrade

## Included
- Public website and workspace typography updated to Times New Roman with clearer sizing for headings, paragraphs, tables and controls.
- Library overview now identifies outstanding and overdue books and displays learner, admission number, class, issue date and return date. Added a printable borrowing register.
- Added Sports & Games workspace for Primary, Junior and Secondary: event setup, learner selection, category/result entry, progression tracking, printable advancing-participant list and printable budget.
- Budget includes food, glucose/refreshments, transport, accommodation, sports equipment and first aid/medical costs.
- Sports arrays participate in the existing shared JSONB persistence and merge system.

## Not yet activated: secure parent publication and certificate enforcement
The public Parent Results Portal uses Supabase RPCs. This update does not change those RPCs or expose private learner data. Publishing sports participants, categories, rankings and results to parents requires a separate secure Supabase migration/RPC with school scoping, publication controls, guardian verification and RLS. Parent SMS/WhatsApp notices must use the existing consent and messaging workflow.

The current leaving-certificate issuance flow also needs an authoritative library-clearance guard and an administrator-approved waiver workflow. The overdue register is now visible, but this update does not claim that every certificate pathway is already blocked.

## Deploy and test
Back up the repository and database. Replace `app.js`, `workspace.html`, `index.html` and `style.css`, preserving all other files. Deploy and test library issue/return, overdue tracking, sports team selection, progression and printouts. Complete the separate Supabase parent-results and certificate-clearance work before advertising those integrations as active.

No Supabase URL, publishable key, existing RPC, authentication flow, membership or existing learner/marks/fee records was changed.
