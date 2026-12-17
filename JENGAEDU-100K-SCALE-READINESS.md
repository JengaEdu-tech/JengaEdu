# JengaEdu — 100,000-school scale readiness plan

## Scope of this release
This package contains an additive public-site marketing refresh and a small, presentation-only workspace polish layer. Existing app logic, Supabase credentials, RPC names, schema, authentication, billing, learner/staff records and report templates are intentionally unchanged. This is **not** a claim that the current deployment has been load-tested or is already proven to serve 100,000 schools.

## Product and experience changes
- Added an enterprise-positioning section to the public homepage, focused on school leadership, staff collaboration and informed school operations.
- Added Open Graph metadata for cleaner link previews when the homepage is shared.
- Added an additive workspace polish stylesheet for subtle card feedback, table scrolling, touch interaction and reduced-motion preferences.
- Preserved existing registration, login, parent results, pricing and support links.

## What 100,000-school readiness actually requires
A CSS or homepage update cannot provide database scale. Before marketing a 100,000-school capacity, implement and verify the following architecture work.

### 1. Tenant isolation and authorization
- Make `school_id` (tenant key) mandatory on every school-owned relational record.
- Enforce Row Level Security (RLS) on every exposed table, view and storage object; default-deny access.
- Derive tenant identity from the authenticated server-side profile/membership, never from a client-supplied school ID alone.
- Add composite indexes that begin with `school_id` for high-volume lookup patterns.
- Add automated cross-tenant tests for reads, inserts, updates, deletes, exports, storage and RPC functions.
- Ensure platform-superadmin access is explicit, audited and separate from ordinary school roles.

### 2. Database and data model
- Keep the current JSONB workspace compatible during staged migration; move high-volume transactional data into normalized relational tables.
- Use pagination/keyset pagination for large learner, attendance, fee, assessment and staff lists. Avoid fetching whole-school datasets into the browser.
- Add uniqueness constraints and idempotency keys for payment callbacks, imports, notifications and bulk actions.
- Review query plans and index usage with realistic multi-school datasets; archive old academic periods under a documented retention policy.
- Use connection pooling and bounded transactions; do not hold database transactions open during external API calls.

### 3. Application and API
- Move privileged operations and secrets to server-side functions; never ship service-role keys to browsers.
- Add rate limits, request validation, timeouts, retry/backoff and idempotency to public and staff-facing endpoints.
- Use background jobs/queues for bulk SMS, PDF generation, imports, exports, report generation and other long-running work.
- Cache only safe, tenant-scoped data; include tenant and permission context in cache keys.
- Add API versioning and backward-compatible migrations.

### 4. Infrastructure and resilience
- Establish production, staging and development environments with separate credentials and data.
- Configure automated backups, point-in-time recovery where available, and regularly test restoration.
- Add uptime, latency, database saturation, queue depth, error-rate and payment-callback monitoring with alerts.
- Define service objectives, incident ownership, escalation procedures and a tested rollback plan.
- Load-test the full stack (not just the homepage) with realistic concurrent users, peak school opening times, exam publication and fee-payment bursts.

### 5. Capacity acceptance gates
Do not claim 100,000-school readiness until the following are measured and signed off:
- Tenant isolation tests pass with zero cross-school data leakage.
- Load tests model 100,000 tenant records and realistic concurrent staff/parent activity, not merely 100,000 registered accounts.
- p95/p99 latency, error rate, database CPU/connections, storage and queue backlog meet agreed service objectives at peak load.
- Backup restoration and regional/provider failure procedures are demonstrated.
- Security review covers RLS, privileged functions, file access, exports, payment callbacks and account recovery.
- A staged rollout proves capacity at increasing traffic levels with rollback criteria.

## Safe deployment sequence
1. Commit and deploy the complete project folder, preserving its directory structure.
2. Deploy to staging first and verify homepage navigation, mobile menu, registration, login, school switching, parent results, reports and printing.
3. Confirm that the new `jengaedu-enterprise-polish.css` loads successfully on `workspace.html`.
4. Run existing regression checks and test with at least two separate school accounts to confirm tenant isolation.
5. Only then promote to production. No database migration is included or required for this presentation-only release.

## Files changed
- `index.html` — homepage messaging, share metadata and enterprise marketing section.
- `workspace.html` — links the additive workspace polish stylesheet.
- `jengaedu-enterprise-polish.css` — new presentation-only stylesheet.
- `JENGAEDU-100K-SCALE-READINESS.md` — architecture and validation plan.
