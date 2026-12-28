# JengaEdu V11 deployment guide

## Before deployment
1. Back up the current GitHub repository and export the live Supabase database.
2. Keep a copy of the currently deployed release for rollback.
3. Deploy this package to a staging site first.

## GitHub
1. Extract this ZIP.
2. Upload the contents of `JengaEdu-main` into the existing repository, preserving all folders.
3. Commit as `JengaEdu V11 enterprise operations and reliability upgrade`.
4. Confirm `workspace.html`, `app.js`, `style.css`, and `sw.js` are updated together.

## Supabase
- This V11 client-side repair/command-centre release introduces no new migration.
- Do not rerun existing migrations blindly. Compare the live migration history with the existing `supabase/migrations` directory and apply only migrations not already applied, in timestamp order.
- Keep Supabase URL and publishable/anon key configuration as currently configured. Never expose a service-role key in browser code.

## Acceptance tests
1. Sign in as a school administrator and open School Command Centre.
2. Confirm each metric and alert opens the correct module.
3. Open Teacher Performance and test every form, save, review, verification, support-plan, observation, learner-check and print action.
4. Sign in as a teacher linked to a profile with teaching assignments. Confirm only assigned classes/subjects appear.
5. Confirm future-dated and duplicate daily lesson records are rejected.
6. Confirm an ordinary teacher cannot submit on behalf of another teacher.
7. Confirm observation evidence starts pending review and is not counted as verified curriculum coverage.
8. Search for a module, learner, admission number, teacher, subject, class, timetable item and fee payment.
9. Test Library, Sports, Transport, Finance, Timetable and Parent Portal using separate school accounts.
10. Test mobile layout and A4/PDF printing.

## Scope and honest limitations
The package retains existing academic, examination, timetable, finance, parent portal, transport, library, sports, communication, billing and multi-school capabilities. V11 specifically repairs Teacher Performance action exposure and validation, corrects global search indexing and adds a School Command Centre.

This is not a complete implementation of every future enterprise roadmap item. Procurement workflows, AI assistant/provider integration, automatic live M-Pesa callback reconciliation, full normalization of legacy JSONB data, field-level authorization review, disaster-recovery restore testing and 100,000-school load testing remain separate engineering and acceptance work. Do not advertise 100,000-school production capacity until the documented tenant-isolation, load, backup-restore and monitoring gates have passed.

No live database migration, deployment or production test has been performed as part of this package.
