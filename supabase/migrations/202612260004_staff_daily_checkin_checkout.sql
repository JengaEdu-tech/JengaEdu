-- JengaEdu daily staff check-in / check-out
-- Run this migration in Supabase SQL Editor. Existing school and learner data is untouched.

create table if not exists public.school_staff_attendance (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  work_date date not null,
  checked_in_at timestamptz,
  checked_in_server_at timestamptz,
  checked_in_offline boolean not null default false,
  checked_out_at timestamptz,
  checked_out_server_at timestamptz,
  checked_out_offline boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint school_staff_attendance_one_per_day unique (school_id,user_id,work_date),
  constraint school_staff_attendance_checkout_after_checkin
    check (checked_out_at is null or checked_in_at is not null)
);

create index if not exists school_staff_attendance_school_date_idx
  on public.school_staff_attendance(school_id,work_date,checked_in_at);

alter table public.school_staff_attendance enable row level security;

drop policy if exists "staff view own attendance and admins view school attendance" on public.school_staff_attendance;
create policy "staff view own attendance and admins view school attendance"
on public.school_staff_attendance for select to authenticated
using (
  user_id = auth.uid()
  or exists (
    select 1 from public.school_memberships m
    where m.school_id = school_staff_attendance.school_id
      and m.user_id = auth.uid() and m.status = 'active'
      and m.role = 'school_admin'
  )
  or public.is_platform_admin()
);

-- Writes are only through the RPCs below. This prevents direct editing of timestamps.
revoke insert, update, delete on public.school_staff_attendance from anon, authenticated;
grant select on public.school_staff_attendance to authenticated;

create or replace function public.jenga_staff_check_in(
  p_school_id uuid,
  p_event_at timestamptz,
  p_offline boolean default false
) returns public.school_staff_attendance
language plpgsql security definer set search_path = public
as $$
declare v_user uuid := auth.uid(); v_date date; v_row public.school_staff_attendance;
begin
  if v_user is null then raise exception 'Please sign in first'; end if;
  if not exists(select 1 from public.school_memberships m join public.schools s on s.id=m.school_id
    where m.school_id=p_school_id and m.user_id=v_user and m.status='active' and s.status='active')
  then raise exception 'You do not have active access to this school'; end if;
  if p_event_at is null or p_event_at > now() + interval '10 minutes' then raise exception 'Invalid check-in time'; end if;
  v_date := (p_event_at at time zone 'Africa/Nairobi')::date;
  insert into public.school_staff_attendance(school_id,user_id,work_date,checked_in_at,checked_in_server_at,checked_in_offline)
  values(p_school_id,v_user,v_date,p_event_at,now(),coalesce(p_offline,false))
  on conflict (school_id,user_id,work_date) do nothing
  returning * into v_row;
  if v_row.id is null then raise exception 'You have already checked in for this school day'; end if;
  return v_row;
end;
$$;

create or replace function public.jenga_staff_check_out(
  p_school_id uuid,
  p_event_at timestamptz,
  p_offline boolean default false
) returns public.school_staff_attendance
language plpgsql security definer set search_path = public
as $$
declare v_user uuid := auth.uid(); v_date date; v_row public.school_staff_attendance;
begin
  if v_user is null then raise exception 'Please sign in first'; end if;
  if not exists(select 1 from public.school_memberships m join public.schools s on s.id=m.school_id
    where m.school_id=p_school_id and m.user_id=v_user and m.status='active' and s.status='active')
  then raise exception 'You do not have active access to this school'; end if;
  if p_event_at is null or p_event_at > now() + interval '10 minutes' then raise exception 'Invalid check-out time'; end if;
  v_date := (p_event_at at time zone 'Africa/Nairobi')::date;
  update public.school_staff_attendance
    set checked_out_at=p_event_at, checked_out_server_at=now(), checked_out_offline=coalesce(p_offline,false), updated_at=now()
    where school_id=p_school_id and user_id=v_user and work_date=v_date and checked_in_at is not null and checked_out_at is null
    returning * into v_row;
  if v_row.id is null then raise exception 'No open check-in was found for this school day, or you have already checked out'; end if;
  return v_row;
end;
$$;

revoke all on function public.jenga_staff_check_in(uuid,timestamptz,boolean) from public;
revoke all on function public.jenga_staff_check_out(uuid,timestamptz,boolean) from public;
grant execute on function public.jenga_staff_check_in(uuid,timestamptz,boolean) to authenticated;
grant execute on function public.jenga_staff_check_out(uuid,timestamptz,boolean) to authenticated;
