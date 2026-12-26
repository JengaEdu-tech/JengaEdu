-- Add school/division-level targeting to existing trip records without altering them.
begin;
alter table public.school_trips
  add column if not exists school_section text not null default 'Whole School';
create index if not exists school_trips_school_section_idx
  on public.school_trips(school_id, school_section, departure_at desc);
commit;
