# JengaEdu complete-upgrade audit — 30 December 2026

## Scope and safety

This audit and maintenance pass used the supplied `JengaEdu-main.zip` as its source. Existing application files, Supabase project URL, existing migrations, data model, school records and feature workflows were retained. No live Supabase connection was made, no SQL was executed, and no school data was modified.

## Verified in this package

- Existing learner, staff, academic, marks, reports, fee, timetable, library, sports, transport, parent portal, messaging, community, billing and owner/partner surfaces remain in the source tree.
- The V11 service-worker cache identifier is `jengaedu-shell-v11-enterprise-20261228`.
- Parent published-document print is scoped to the selected `.parent-download-card` and its own sandboxed document iframe; it does not intentionally collect adjacent portal cards into the print window.
- The project keeps its configured Supabase URL in the client application. No service-role key was added to browser code.
- Existing migration files were preserved without attempting to re-run them.

## Corrections made

1. Repaired a stale V10 regression assertion that still expected a V10 service-worker cache even though the project is V11.
2. Added five V11 regression checks covering release/cache identity, parent document print scoping, sandboxed preview, offline/network-first service-worker behaviour and explicit security limitation documentation.
3. Added `tools/validate-release.cjs`, a local, non-destructive validation command. It checks syntax for the main application/service-worker scripts and runs all `tests/*.test.cjs` files.
4. Added this audit report.

## Validation result

Command: `node tools/validate-release.cjs`

- JavaScript syntax checks: passed for `app.js`, `sw.js`, `partner-centre.js` and `sponsor-ticker.js`.
- Automated tests: **30 passed, 0 failed**.
- HTML local-reference check included in the existing regression suite: passed.

These are local source/package checks. They do not establish successful live deployment, real-browser print fidelity, production database security, provider delivery or payment settlement.

## High-priority work still required before calling the platform fully enterprise-ready

### Critical — authorization and multi-school isolation

`SECURITY.md` documents that most legacy school records are stored in a shared JSONB row and that role-gated access cannot provide strict per-field or per-learner isolation. A teacher with access to that row may technically submit changes to other JSON fields. A normalized, tenant-keyed schema with tested RLS and server-side authorization is required. This is a breaking-risk migration and must be designed with a backup, data reconciliation, dual-read/dual-write or staged cutover, rollback plan and tests using separate school and staff accounts. It was not safe to invent and apply this migration from a ZIP without inspecting the live schema and data.

### High — parent portal completeness

The parent portal contains authenticated learner linking, published documents, payment history, trips, requests and independent published-document print actions. The existing project notes also identify gaps between parent-facing reports and the full staff report renderer. Full report parity, independent report/permission/receipt/fee-statement artifacts, and end-to-end access checks still require representative school data and real parent accounts. The source notes say parent portal publication and some data views depend on migrations and backend RPCs being deployed.

### High — finance and payment operations

The repository contains fee workflows, payment submission/verification and subscription/billing migrations. Live M-Pesa callback processing, reconciliation, reversal/approval controls, provider secrets, duplicate callback behaviour and financial audit completeness cannot be verified locally. Do not treat an initiated or submitted payment as settled until server-side provider confirmation and reconciliation are verified.

### High — backup, restore and operational resilience

Automated backup scheduling, restore drills, retention, tenant-scoped recovery and incident monitoring need live infrastructure and a documented recovery objective. No restore was attempted because this package contains no live database snapshot.

### Medium/high — additional modules

Timetable documentation explicitly records limitations in the automatic constraint solver (pathway/elective groups, room capacity, teacher availability, consecutive periods and workload optimization). AI question-paper generation and other provider-backed integrations need secret configuration and live provider acceptance tests. Community, library, staff, sports, transport, communication and partner workflows need role-by-role and device/browser acceptance tests.

## Deployment guidance

- Do not replace or reset the production database.
- Do not run all SQL files blindly. Apply only migrations confirmed missing from the target Supabase project, in dependency order, after a verified backup.
- Keep Supabase service-role and provider secrets in Edge Function secrets only.
- Deploy the files to a staging copy first, test a staff account for each role and a parent account, verify downloads/printing on Android and desktop, and test payment callbacks with provider sandbox credentials.
- Keep the previous deployment ZIP and a tested rollback path.

## Honest release status

This is a safe source-level maintenance and validation release, not a claim that every enterprise roadmap item is now implemented. The remaining critical work depends on live schema inspection, migration history, test accounts, payment-provider configuration and operational acceptance tests.
