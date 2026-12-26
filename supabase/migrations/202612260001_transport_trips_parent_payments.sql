-- JengaEdu V10: school trips, transport planning and parent payment verification.
-- Additive only: preserves existing school_state_shared JSONB and all school records.
-- Payments are posted to the legacy fee ledger only after authorised staff verification.
begin;

create table if not exists public.school_trips (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  title text not null check (char_length(title) between 3 and 160),
  school_section text not null default 'Whole School',
  description text not null default '',
  destination text not null,
  places_to_visit text[] not null default '{}',
  departure_at timestamptz,
  return_at timestamptz,
  target_classes text[] not null default '{}',
  target_learner_ids text[] not null default '{}',
  max_learners integer check (max_learners is null or max_learners > 0),
  vehicle_registration text,
  vehicle_capacity integer check (vehicle_capacity is null or vehicle_capacity > 0),
  driver_name text,
  driver_phone text,
  teacher_in_charge text not null,
  accompanying_teachers text[] not null default '{}',
  price_per_learner numeric(12,2) not null check (price_per_learner >= 0),
  payment_phone text,
  payment_method text not null default 'M-Pesa' check (payment_method in ('M-Pesa','Bank','Other')),
  payment_account text,
  payment_deadline date,
  status text not null default 'draft' check (status in ('draft','published','cancelled','completed')),
  journey_status text not null default 'scheduled' check (journey_status in ('scheduled','departed','returned')) ,
  vehicle_lat double precision,
  vehicle_lng double precision,
  location_updated_at timestamptz,
  created_by uuid not null references auth.users(id),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.school_trips add column if not exists school_section text not null default 'Whole School';
create index if not exists school_trips_school_status_idx on public.school_trips(school_id,status,departure_at);
alter table public.school_trips enable row level security;
drop policy if exists school_trips_staff_manage on public.school_trips;
create policy school_trips_staff_manage on public.school_trips for all to authenticated
 using (public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff','bursar']) or public.is_school_platform_owner())
 with check (public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff','bursar']) or public.is_school_platform_owner());
create or replace function public.jengaedu_parent_trip_eligible(p_school_id uuid,p_learner_id text,p_classes text[],p_learner_ids text[])
returns boolean language sql stable security definer set search_path=public,auth,pg_temp as $$
 select exists(
  select 1 from public.school_portal_links pl
  join public.school_state_shared ss on ss.id=pl.school_id::text
  cross join lateral jsonb_array_elements(coalesce(ss.data->'learners','[]'::jsonb)) learner(item)
  where pl.school_id=p_school_id and pl.user_id=auth.uid() and pl.learner_id=p_learner_id
   and pl.portal_role in ('parent','learner') and learner.item->>'id'=p_learner_id
   and (coalesce(cardinality(p_classes),0)=0 or learner.item->>'class'=any(p_classes))
   and (coalesce(cardinality(p_learner_ids),0)=0 or p_learner_id=any(p_learner_ids))
 );
$$;
revoke all on function public.jengaedu_parent_trip_eligible(uuid,text,text[],text[]) from public,anon;
grant execute on function public.jengaedu_parent_trip_eligible(uuid,text,text[],text[]) to authenticated;

drop policy if exists school_trips_parent_read on public.school_trips;
create policy school_trips_parent_read on public.school_trips for select to authenticated using (
 status='published' and exists(select 1 from public.school_portal_links pl where pl.school_id=school_trips.school_id and pl.user_id=auth.uid() and public.jengaedu_parent_trip_eligible(school_trips.school_id,pl.learner_id,school_trips.target_classes,school_trips.target_learner_ids))
);
grant select,insert,update,delete on public.school_trips to authenticated;

create table if not exists public.school_payment_settings (
 school_id uuid primary key references public.schools(id) on delete cascade,
 payment_phone text,
 paybill text,
 till_number text,
 account_reference text default 'Learner admission number',
 payment_instructions text,
 updated_by uuid references auth.users(id),
 updated_at timestamptz not null default now()
);
alter table public.school_payment_settings enable row level security;
drop policy if exists school_payment_settings_staff_manage on public.school_payment_settings;
create policy school_payment_settings_staff_manage on public.school_payment_settings for all to authenticated
 using (public.has_school_role(school_id,array['school_admin','headteacher','bursar','accountant']) or public.is_school_platform_owner())
 with check (public.has_school_role(school_id,array['school_admin','headteacher','bursar','accountant']) or public.is_school_platform_owner());
drop policy if exists school_payment_settings_parent_read on public.school_payment_settings;
create policy school_payment_settings_parent_read on public.school_payment_settings for select to authenticated using (
 exists(select 1 from public.school_portal_links pl where pl.school_id=school_payment_settings.school_id and pl.user_id=auth.uid())
);
grant select,insert,update on public.school_payment_settings to authenticated;

create table if not exists public.parent_payment_submissions (
 id uuid primary key default gen_random_uuid(),
 school_id uuid not null references public.schools(id) on delete cascade,
 learner_id text not null,
 purpose text not null check (purpose in ('school_fee','trip')),
 trip_id uuid references public.school_trips(id) on delete restrict,
 amount numeric(12,2) not null check (amount > 0),
 term text,
 academic_year text,
 collector_name text not null,
 payment_phone text,
 mpesa_code text not null,
 status text not null default 'pending_verification' check (status in ('pending_verification','verified','rejected')),
 receipt_number text,
 parent_user_id uuid not null references auth.users(id),
 verified_by uuid references auth.users(id),
 verified_at timestamptz,
 rejection_reason text,
 created_at timestamptz not null default now(),
 unique(school_id,mpesa_code)
);
create index if not exists parent_payment_school_status_idx on public.parent_payment_submissions(school_id,status,created_at desc);
create index if not exists parent_payment_learner_idx on public.parent_payment_submissions(school_id,learner_id,created_at desc);
alter table public.parent_payment_submissions enable row level security;
drop policy if exists parent_payment_staff_read on public.parent_payment_submissions;
create policy parent_payment_staff_read on public.parent_payment_submissions for select to authenticated
 using (public.has_school_role(school_id,array['school_admin','headteacher','bursar','accountant','teacher','staff']) or public.is_school_platform_owner());
drop policy if exists parent_payment_parent_read on public.parent_payment_submissions;
create policy parent_payment_parent_read on public.parent_payment_submissions for select to authenticated using (parent_user_id=auth.uid());
grant select on public.parent_payment_submissions to authenticated;

create or replace function public.submit_parent_payment(
 p_school_id uuid,p_learner_id text,p_purpose text,p_amount numeric,p_collector_name text,
 p_payment_phone text,p_mpesa_code text,p_trip_id uuid default null,p_term text default null,p_academic_year text default null
) returns uuid language plpgsql security definer set search_path=public,auth,pg_temp as $$
declare v_class text; v_trip public.school_trips%rowtype; v_id uuid;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 if p_amount is null or p_amount<=0 or p_amount>10000000 then raise exception 'Enter a valid payment amount'; end if;
 if length(trim(coalesce(p_mpesa_code,'')))<6 or length(trim(p_mpesa_code))>30 then raise exception 'Enter a valid M-Pesa transaction code'; end if;
 select l.item->>'class' into v_class from public.school_portal_links pl
 join public.school_state_shared ss on ss.id=pl.school_id::text
 cross join lateral jsonb_array_elements(coalesce(ss.data->'learners','[]'::jsonb)) l(item)
 where pl.school_id=p_school_id and pl.user_id=auth.uid() and pl.learner_id=p_learner_id
 and pl.portal_role in ('parent','learner') and l.item->>'id'=p_learner_id limit 1;
 if v_class is null then raise exception 'This learner is not linked to your parent portal account'; end if;
 if p_purpose not in ('school_fee','trip') then raise exception 'Invalid payment purpose'; end if;
 if not exists(select 1 from public.school_memberships m join auth.users u on u.id=m.user_id where m.school_id=p_school_id and m.status='active' and m.role=any(array['school_admin','teacher','bursar','accountant']) and coalesce(nullif(u.raw_user_meta_data->>'full_name',''),nullif(u.raw_user_meta_data->>'name',''),u.email,'School staff')=trim(p_collector_name)) then raise exception 'Select an active teacher, bursar or authorised school collector'; end if;
 if p_purpose='school_fee' then
  select coalesce(ss.data->'settings'->>'term',p_term),coalesce(ss.data->'settings'->>'year',p_academic_year) into p_term,p_academic_year from public.school_state_shared ss where ss.id=p_school_id::text;
 end if;
 if p_purpose='trip' then
  select * into v_trip from public.school_trips where id=p_trip_id and school_id=p_school_id and status='published' for update;
  if not found then raise exception 'This trip is not available for payment'; end if;
  if cardinality(v_trip.target_classes)>0 and not (v_class=any(v_trip.target_classes)) then raise exception 'This learner is not eligible for this trip'; end if;
  if cardinality(v_trip.target_learner_ids)>0 and not (p_learner_id=any(v_trip.target_learner_ids)) then raise exception 'This learner is not on the trip invitation list'; end if;
  if (select coalesce(sum(amount),0) from public.parent_payment_submissions where trip_id=v_trip.id and learner_id=p_learner_id and status<>'rejected') + p_amount > v_trip.price_per_learner then raise exception 'This payment would exceed the trip price for this learner'; end if;
  if v_trip.max_learners is not null and (select count(distinct learner_id) from public.parent_payment_submissions where trip_id=v_trip.id and status<>'rejected') >= v_trip.max_learners and not exists(select 1 from public.parent_payment_submissions where trip_id=v_trip.id and learner_id=p_learner_id and status<>'rejected') then raise exception 'This trip has reached its learner limit'; end if;
 elsif p_trip_id is not null then raise exception 'A school-fee payment cannot reference a trip'; end if;
 insert into public.parent_payment_submissions(school_id,learner_id,purpose,trip_id,amount,term,academic_year,collector_name,payment_phone,mpesa_code,parent_user_id)
 values(p_school_id,p_learner_id,p_purpose,p_trip_id,p_amount,nullif(p_term,''),nullif(p_academic_year,''),trim(p_collector_name),nullif(trim(p_payment_phone),''),upper(trim(p_mpesa_code)),auth.uid())
 returning id into v_id;
 return v_id;
end $$;
revoke all on function public.submit_parent_payment(uuid,text,text,numeric,text,text,text,uuid,text,text) from public,anon;
grant execute on function public.submit_parent_payment(uuid,text,text,numeric,text,text,text,uuid,text,text) to authenticated;

create or replace function public.confirm_parent_payment(p_submission_id uuid,p_accept boolean,p_rejection_reason text default null)
returns jsonb language plpgsql security definer set search_path=public,auth,pg_temp as $$
declare v public.parent_payment_submissions%rowtype; v_receipt text; v_learner jsonb; v_class text; v_school_name text;
begin
 select * into v from public.parent_payment_submissions where id=p_submission_id for update;
 if not found then raise exception 'Payment submission not found'; end if;
 if not (public.has_school_role(v.school_id,array['school_admin','headteacher','bursar','accountant']) or public.is_school_platform_owner()) then raise exception 'Only an authorised bursar or school administrator can verify payments'; end if;
 if v.status<>'pending_verification' then raise exception 'This payment has already been processed'; end if;
 if not p_accept then
  update public.parent_payment_submissions set status='rejected',rejection_reason=left(coalesce(p_rejection_reason,'Payment could not be verified'),300),verified_by=auth.uid(),verified_at=now() where id=v.id;
  return jsonb_build_object('ok',true,'status','rejected');
 end if;
 if exists(select 1 from public.school_state_shared ss,jsonb_array_elements(coalesce(ss.data->'payments','[]'::jsonb)) p where ss.id=v.school_id::text and upper(coalesce(p->>'mpesaCode',p->>'receipt',''))=upper(v.mpesa_code)) then raise exception 'This M-Pesa code already exists in the school fee ledger'; end if;
 v_receipt:='JGE-'||to_char(now(),'YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 update public.parent_payment_submissions set status='verified',receipt_number=v_receipt,verified_by=auth.uid(),verified_at=now(),rejection_reason=null where id=v.id;
 if v.purpose='school_fee' then
  select l.item->>'class' into v_class from public.school_state_shared ss cross join lateral jsonb_array_elements(coalesce(ss.data->'learners','[]'::jsonb)) l(item) where ss.id=v.school_id::text and l.item->>'id'=v.learner_id limit 1;
  update public.school_state_shared set data=jsonb_set(data,'{payments}',coalesce(data->'payments','[]'::jsonb)||jsonb_build_array(jsonb_build_object(
   'id',v.id::text,'learner',v.learner_id,'class',coalesce(v_class,''),'amount',v.amount,'method','M-Pesa (Parent Portal)',
   'receipt',v_receipt,'mpesaCode',v.mpesa_code,'date',now(),'term',coalesce(v.term,''),'year',coalesce(v.academic_year,''),
   'enteredBy',v.collector_name,'createdAt',now(),'verifiedReceipt',v_receipt,'parentPaymentId',v.id::text
  )),true),updated_at=now() where id=v.school_id::text;
  if not found then raise exception 'School fee ledger is not available; payment was not posted'; end if;
 end if;
 return jsonb_build_object('ok',true,'status','verified','receipt_number',v_receipt,'mpesa_code',v.mpesa_code,'amount',v.amount,'purpose',v.purpose);
end $$;
revoke all on function public.confirm_parent_payment(uuid,boolean,text) from public,anon;
grant execute on function public.confirm_parent_payment(uuid,boolean,text) to authenticated;

create or replace function public.get_my_parent_payment_history(p_school_id uuid,p_learner_id text)
returns setof public.parent_payment_submissions language sql stable security definer set search_path=public,auth,pg_temp as $$
 select p.* from public.parent_payment_submissions p
 where p.school_id=p_school_id and p.learner_id=p_learner_id and p.parent_user_id=auth.uid()
 and exists(select 1 from public.school_portal_links l where l.school_id=p_school_id and l.learner_id=p_learner_id and l.user_id=auth.uid())
 order by p.created_at desc;
$$;
revoke all on function public.get_my_parent_payment_history(uuid,text) from public,anon;
grant execute on function public.get_my_parent_payment_history(uuid,text) to authenticated;

create or replace function public.get_school_payment_collectors(p_school_id uuid)
returns table(user_id uuid,display_name text,role text) language sql stable security definer set search_path=public,auth,pg_temp as $$
 select m.user_id,coalesce(nullif(u.raw_user_meta_data->>'full_name',''),nullif(u.raw_user_meta_data->>'name',''),u.email,'School staff'),m.role
 from public.school_memberships m join auth.users u on u.id=m.user_id
 where m.school_id=p_school_id and m.status='active' and m.role=any(array['school_admin','teacher','bursar','accountant'])
 and exists(select 1 from public.school_portal_links pl where pl.school_id=p_school_id and pl.user_id=auth.uid())
 order by case m.role when 'bursar' then 1 when 'accountant' then 2 when 'teacher' then 3 else 4 end,2;
$$;
revoke all on function public.get_school_payment_collectors(uuid) from public,anon;
grant execute on function public.get_school_payment_collectors(uuid) to authenticated;

commit;
