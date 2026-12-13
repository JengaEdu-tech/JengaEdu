-- JengaEdu sponsor board: public read-only, creator publishes through SQL Editor.
-- Run this after 202612130001_assessment_sponsor_upgrade.sql.
-- Do not add client-side INSERT/UPDATE/DELETE policies for this table.

alter table public.jengaedu_sponsor_board enable row level security;

drop policy if exists "School users can manage sponsor acknowledgements" on public.jengaedu_sponsor_board;
drop policy if exists "Platform creator can manage sponsor acknowledgements" on public.jengaedu_sponsor_board;
drop policy if exists "Public can view verified sponsor acknowledgements" on public.jengaedu_sponsor_board;

create policy "Public can view verified sponsor acknowledgements"
on public.jengaedu_sponsor_board
for select
to anon, authenticated
using (verified = true);

-- Revoke all client write permissions. The platform creator publishes by running
-- INSERT/UPDATE/DELETE statements in Supabase SQL Editor using the postgres role.
revoke insert, update, delete, truncate, references, trigger
on table public.jengaedu_sponsor_board from anon, authenticated;
grant select on table public.jengaedu_sponsor_board to anon, authenticated;

-- Example: replace the UUID with a real school id from public.schools.
-- Run manually in Supabase SQL Editor as the platform creator:
-- insert into public.jengaedu_sponsor_board
--   (school_id, school_name, sponsor_name, category, contribution,
--    acknowledged_on, notes, verified)
-- values
--   ('00000000-0000-0000-0000-000000000000', 'Example School',
--    'Example NGO', 'NGO', 'Learning materials donation',
--    current_date, 'Published by JengaEdu creator', true);
