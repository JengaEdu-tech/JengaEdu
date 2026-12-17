# JengaEdu Sports & Library button wiring repair

## Root cause addressed
The Sports & Games and Library page action functions were declared inside `show(page)`. Their markup used inline `onclick` handlers, which execute in the global browser scope. The local functions were therefore not reachable by those handlers, so buttons could appear but do nothing or report an undefined function.

## Fix
- Explicitly expose the Library & Inventory action functions on `window`.
- Explicitly expose Sports & Games action functions on `window`.
- Keep functions in the existing school database and UI scope.
- Update the workspace app.js version to bypass stale browser cache.
- No SQL migration, Supabase schema change, or school-record deletion is included.

## Deployment
Replace the project files in GitHub with this ZIP's extracted contents, commit, wait for deployment, then close and reopen the app or hard-refresh the browser. Test Create Competition, Register Book, Issue/Return Book, Allocate Games Funds, and Print reports.

## Validation limitation
This fixes the confirmed JavaScript scope issue in the supplied source. Live Supabase persistence, popup permissions and production deployment still require testing.
