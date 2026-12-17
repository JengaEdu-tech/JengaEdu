# JengaEdu Phases 1–5 — Consolidated Release

This package combines the existing Phase 1 multi-school foundation and security work with the Phase 2 dashboard, Phase 3 module refresh, Phase 4 school controls, and Phase 5 multi-user portal and operations features. It also adds the partner advertising ticker and catalogue/search improvements for Library and Sports.

## New in this package
- Continuous left-to-right Partner Spotlight ticker on the public website, sign-in screen, and authenticated workspace. The ticker pauses on hover and respects reduced-motion settings.
- Advertisements are intentionally labelled as partner promotions. The initial copy identifies partner categories (banking, education, technology/connectivity and community sponsors), not confirmed contracted brands. Replace campaign entries in `sponsor-ticker.js` only after receiving sponsor approval and verified destination URLs.
- Library catalogue now includes title, author, ISBN/code, category, copy availability and live search, alongside existing overdue tracking, borrowing register, stock transactions and low-stock alerts.
- Sports register now has searchable competitions, section filtering and searchable participant results, retaining existing event, advancement, print and financial-ledger workflows.

## Phase 1 security boundary — important
The repository contains multi-school membership/approval migrations, staff-role policies, portal-specific RLS and server-side functions. However, much of the legacy school data is still stored in one shared JSONB document. RLS can isolate schools and restrict membership, but cannot reliably hide individual JSON fields from different staff roles inside that document. This package does not claim full field-level least-privilege isolation, automated backups, or a live disaster-recovery test. Complete the data-normalization and access review before storing sensitive production data or onboarding untrusted accounts.

## Deployment
1. Back up the GitHub repository and export the live Supabase database/state before deployment.
2. Upload the full contents of `JengaEdu-main` to the existing GitHub repository, preserving all folders.
3. Review and apply only the Supabase migrations that have not already been applied, in timestamp order. In particular, confirm the Phase 5 portal/operations migration and the existing December 14 parent-results migration are applied. Do not rerun non-idempotent migrations blindly.
4. Deploy the existing Edge Functions documented in `JENGAEDU-PHASE-5-UPGRADE.md`, `BULK-MESSAGING-SETUP.md` and `PARENT-NOTIFICATIONS-AND-PRINT-SETUP.md`; set provider secrets only in Supabase.
5. Confirm `sponsor-ticker.css` and `sponsor-ticker.js` are published at the repository root with `index.html` and `workspace.html`.
6. Test sign-in, school switching/isolation, staff roles, learner and fee records, library issue/return, sports entry/advancement, printouts, portal invitations and messaging with separate test accounts before production use.

## Validation performed for this package
- JavaScript syntax check (`node --check app.js`).
- Static checks for ticker inclusion on public/login/workspace surfaces and presence of the Library/Sports search controls.
- Existing Supabase migrations and Edge Functions were not executed against a live project because no project credentials were supplied. SMS, WhatsApp, M-Pesa, AI-provider calls, RLS matrices, and parent portal access must be tested in the user's Supabase project.
