-- JengaEdu: harden school workspace tenant isolation.
-- Apply AFTER the existing multi-school, roles, and public-parent-results migrations.
-- Preserves existing JSONB workspace data. Back up production first.
--
-- Normal users: only their ACTIVE school's workspace, while the school is ACTIVE.
-- Platform owner: cross-school access for platform operations.
-- Platform managers: no automatic cross-school learner-data access.
-- Existing members retain write access to avoid breaking current workflows.
-- This is tenant isolation, NOT yet per-module teacher/bursar/librarian authorization.

begin;

create or replace function public.jengaedu_can_access_school_state(p_school_key text)
returns boolean
language sql stable security definer
set search_path = public, auth, pg_temp
as $$
  select auth.uid() is not null
    and (
      public.is_platform_owner()
      or exists (
        select 1
        from public.schools s
        join public.school_memberships m on m.school_id = s.id
        where s.id::text = p_school_key
          and s.status = 'active'
          and m.user_id = auth.uid()
          and m.status = 'active'
      )
    );
$$;

revoke all on function public.jengaedu_can_access_school_state(text) from public, anon;
grant execute on function public.jengaedu_can_access_school_state(text) to authenticated;

do $$
declare p record;
begin
  for p in
    select policyname from pg_policies
    where schemaname = 'public' and tablename = 'school_state_shared'
  loop
    execute format('drop policy if exists %I on public.school_state_shared', p.policyname);
  end loop;
end $$;

alter table public.school_state_shared enable row level security;
alter table public.school_state_shared force row level security;

create policy jengaedu_state_select_own_school
on public.school_state_shared for select to authenticated
using (public.jengaedu_can_access_school_state(id));

create policy jengaedu_state_insert_own_school
on public.school_state_shared for insert to authenticated
with check (public.jengaedu_can_access_school_state(id));

create policy jengaedu_state_update_own_school
on public.school_state_shared for update to authenticated
using (public.jengaedu_can_access_school_state(id))
with check (public.jengaedu_can_access_school_state(id));

-- Workspace deletion must go through controlled school lifecycle procedures.
revoke all on public.school_state_shared from anon;
revoke delete on public.school_state_shared from authenticated;
grant select, insert, update on public.school_state_shared to authenticated;

commit;

-- Post-deployment checks (run as database administrator):
-- SELECT policyname, cmd, roles, qual, with_check FROM pg_policies
-- WHERE schemaname='public' AND tablename='school_state_shared';
-- SELECT relrowsecurity, relforcerowsecurity FROM pg_class
-- WHERE oid='public.school_state_shared'::regclass;
-- SELECT s.id, s.name, (st.id IS NOT NULL) AS has_workspace
-- FROM public.schools s LEFT JOIN public.school_state_shared st ON st.id=s.id::text;
