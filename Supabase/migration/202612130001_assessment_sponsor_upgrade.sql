-- JengaEdu assessment/sponsor upgrade support.
-- Assessment marks remain in school_state_shared. This public directory table
-- is designed for factual sponsor acknowledgements, not political endorsements.
create table if not exists public.jengaedu_sponsor_board (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  school_name text not null,
  sponsor_name text not null,
  category text not null,
  contribution text not null,
  acknowledged_on date,
  notes text,
  verified boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.jengaedu_sponsor_board enable row level security;
drop policy if exists "Public can view verified sponsor acknowledgements" on public.jengaedu_sponsor_board;
create policy "Public can view verified sponsor acknowledgements" on public.jengaedu_sponsor_board
for select to anon, authenticated using (verified = true);
drop policy if exists "School users can manage sponsor acknowledgements" on public.jengaedu_sponsor_board;
-- Writes are intentionally limited to authenticated users. Production deployments
-- should add a school-membership check matching the project's school membership table.
create policy "School users can manage sponsor acknowledgements" on public.jengaedu_sponsor_board
for all to authenticated using (public.is_school_member(school_id)) with check (public.is_school_member(school_id));
grant select on public.jengaedu_sponsor_board to anon, authenticated;
grant insert, update, delete on public.jengaedu_sponsor_board to authenticated;
