# JengaEdu Teachers Community release

Adds an integrated, open-membership teacher community at `/community/` while retaining the existing public events/opportunities board at `/community/public-board.html`.

Core capabilities: open account registration, profiles, discussion posts, categories, comments, reactions, open/private groups, group posts, direct messaging, resource discovery, Supabase Realtime refresh and row-level security.

Database migration: `Supabase/migration/202612250005_teachers_community.sql`.

The community is linked from the existing JengaEdu workspace navigation. Existing school login and school data flows are not replaced.
