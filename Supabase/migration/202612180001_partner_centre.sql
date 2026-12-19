-- JengaEdu Partnership Centre — additive migration
-- Run in Supabase SQL Editor. Public visitors can submit enquiries only.
-- The public client cannot read, approve, update or delete applications.
begin;
create table if not exists public.jengaedu_partner_applications(
 id uuid primary key default gen_random_uuid(),
 organisation_name text not null check(length(trim(organisation_name)) between 2 and 180),
 organisation_type text not null check(length(trim(organisation_type)) between 2 and 100),
 contact_person text not null check(length(trim(contact_person)) between 2 and 120),
 email text not null check(length(trim(email)) between 5 and 180),
 phone text not null check(length(trim(phone)) between 5 and 40),
 interest text not null check(length(trim(interest)) between 2 and 120),
 proposal text not null check(length(trim(proposal)) between 30 and 3000),
 status text not null default 'pending' check(status in ('pending','under_review','approved','declined','closed')),
 internal_notes text not null default '',
 created_at timestamptz not null default now(),
 reviewed_at timestamptz,
 reviewed_by uuid references auth.users(id)
);
create index if not exists jengaedu_partner_applications_status_idx on public.jengaedu_partner_applications(status,created_at desc);
alter table public.jengaedu_partner_applications enable row level security;
drop policy if exists "Public may submit partner applications" on public.jengaedu_partner_applications;
create policy "Public may submit partner applications" on public.jengaedu_partner_applications
 for insert to anon,authenticated with check(
  status='pending' and internal_notes='' and reviewed_at is null and reviewed_by is null
 );
revoke all on public.jengaedu_partner_applications from anon,authenticated;
grant insert on public.jengaedu_partner_applications to anon,authenticated;
-- Creator reviews applications only in Supabase SQL Editor using postgres role.
-- No public select/update/delete policy is intentionally provided.
commit;
