-- JengaEdu: controlled learner leave-out permits.
-- Additive migration. Existing learner, attendance, and school records are untouched.
begin;

create table if not exists public.school_leaveout_permits (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  learner_id text not null,
  learner_name text not null,
  admission_number text not null,
  class_name text not null,
  permit_number text not null,
  issued_at timestamptz not null default now(),
  departure_date date not null,
  departure_time time not null,
  expected_return_time time,
  destination text not null,
  reason text not null,
  collected_by text,
  collector_relationship text,
  collector_phone text,
  authorised_by_name text not null,
  authorised_by uuid not null references auth.users(id),
  authoriser_role text not null default 'Class Teacher',
  school_stamp_data text,
  authoriser_signature_data text,
  status text not null default 'issued' check (status in ('issued','revoked','used')),
  gate_exit_time timestamptz,
  gatekeeper_name text,
  gate_notes text,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references auth.users(id),
  unique(school_id, permit_number)
);

alter table public.school_leaveout_permits add column if not exists authoriser_signature_data text;

create index if not exists school_leaveout_school_date_idx
  on public.school_leaveout_permits(school_id, departure_date desc, created_at desc);
create index if not exists school_leaveout_learner_idx
  on public.school_leaveout_permits(school_id, learner_id, departure_date desc);

alter table public.school_leaveout_permits enable row level security;

drop policy if exists leaveout_staff_read on public.school_leaveout_permits;
create policy leaveout_staff_read on public.school_leaveout_permits
 for select to authenticated
 using (public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff']) or public.is_school_platform_owner());

drop policy if exists leaveout_staff_insert on public.school_leaveout_permits;
create policy leaveout_staff_insert on public.school_leaveout_permits
 for insert to authenticated
 with check (
   (public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff']) or public.is_school_platform_owner())
   and authorised_by=auth.uid() and status='issued'
 );

drop policy if exists leaveout_staff_update on public.school_leaveout_permits;
create policy leaveout_staff_update on public.school_leaveout_permits
 for update to authenticated
 using (public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff']) or public.is_school_platform_owner())
 with check (public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff']) or public.is_school_platform_owner());

grant select,insert,update on public.school_leaveout_permits to authenticated;

-- Public portal lookup: requires the same school + admission number + full name
-- that the results portal uses. Only currently-issued permits are returned.
create or replace function public.get_public_learner_leaveout_permits(
 p_school_id uuid, p_admission text, p_name text
) returns jsonb
language plpgsql stable security definer set search_path=public,auth,pg_temp as $$
declare v_learner jsonb; v_permits jsonb; v_school jsonb;
begin
 if p_school_id is null or length(trim(coalesce(p_admission,'')))<1 or length(trim(coalesce(p_name,'')))<2 then
   return jsonb_build_object('ok',false,'permits','[]'::jsonb);
 end if;
 select l.item into v_learner
 from public.school_state_shared ss
 join public.schools sc on sc.id::text=ss.id and sc.status='active'
 cross join lateral jsonb_array_elements(coalesce(ss.data->'learners','[]'::jsonb)) l(item)
 where sc.id=p_school_id
   and lower(trim(coalesce(l.item->>'adm','')))=lower(trim(p_admission))
   and lower(regexp_replace(trim(coalesce(l.item->>'name','')),'[[:space:]]+',' ','g'))=
       lower(regexp_replace(trim(p_name),'[[:space:]]+',' ','g'))
   and coalesce(l.item->>'status','')<>'Archived'
 limit 1;
 if v_learner is null then return jsonb_build_object('ok',false,'permits','[]'::jsonb); end if;
 select coalesce(jsonb_agg(jsonb_build_object(
   'permit_number',p.permit_number,'learner_name',p.learner_name,
   'admission_number',p.admission_number,'class_name',p.class_name,
   'issued_at',p.issued_at,'departure_date',p.departure_date,
   'departure_time',p.departure_time,'expected_return_time',p.expected_return_time,
   'destination',p.destination,'reason',p.reason,'collected_by',p.collected_by,
   'collector_relationship',p.collector_relationship,'collector_phone',p.collector_phone,
   'authorised_by_name',p.authorised_by_name,'authoriser_role',p.authoriser_role,
   'authoriser_signature_data',p.authoriser_signature_data,
   'status',p.status,'school_stamp_data',p.school_stamp_data
 ) order by p.created_at desc),'[]'::jsonb) into v_permits
 from public.school_leaveout_permits p
 where p.school_id=p_school_id and p.learner_id=v_learner->>'id'
   and p.status='issued' and p.departure_date>=current_date-interval '90 days';
 select jsonb_build_object(
   'name',coalesce(ss.data->'settings'->>'school',sc.name),
   'motto',coalesce(ss.data->'settings'->>'motto',''),
   'logo',coalesce(ss.data->'settings'->>'logo',ss.data->'settings'->>'schoolLogo',''),
   'stamp',coalesce(ss.data->'settings'->>'schoolStamp',ss.data->'settings'->>'stampData','')
 ) into v_school
 from public.schools sc join public.school_state_shared ss on ss.id=sc.id::text
 where sc.id=p_school_id;
 return jsonb_build_object('ok',true,'permits',v_permits,'school',v_school);
end $$;
revoke all on function public.get_public_learner_leaveout_permits(uuid,text,text) from public;
grant execute on function public.get_public_learner_leaveout_permits(uuid,text,text) to anon,authenticated;



-- Parent/learner requests for absence, late arrival and early departure.
create table if not exists public.school_attendance_permission_requests (
 id uuid primary key default gen_random_uuid(),
 school_id uuid not null references public.schools(id) on delete cascade,
 learner_id text not null,
 learner_name text not null,
 admission_number text not null,
 class_name text not null,
 permission_type text not null check(permission_type in ('absence','late_arrival','early_departure')),
 start_date date not null,
 end_date date not null,
 reason text not null check(char_length(reason) between 5 and 1200),
 evidence_data text,
 status text not null default 'pending' check(status in ('pending','approved','rejected','more_info')),
 review_comment text,
 reviewed_by uuid references auth.users(id),
 reviewed_at timestamptz,
 created_at timestamptz not null default now(),
 check(end_date>=start_date),
 check(evidence_data is null or (length(evidence_data)<=2200000 and evidence_data like 'data:image/%'))
);
create index if not exists school_attendance_permission_school_idx
 on public.school_attendance_permission_requests(school_id,class_name,status,created_at desc);
create index if not exists school_attendance_permission_learner_idx
 on public.school_attendance_permission_requests(school_id,learner_id,created_at desc);
alter table public.school_attendance_permission_requests enable row level security;
drop policy if exists attendance_permission_staff_read on public.school_attendance_permission_requests;
create policy attendance_permission_staff_read on public.school_attendance_permission_requests
 for select to authenticated
 using(public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff']) or public.is_school_platform_owner());
drop policy if exists attendance_permission_staff_update on public.school_attendance_permission_requests;
create policy attendance_permission_staff_update on public.school_attendance_permission_requests
 for update to authenticated
 using(public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff']) or public.is_school_platform_owner())
 with check(public.has_school_role(school_id,array['school_admin','headteacher','teacher','staff']) or public.is_school_platform_owner());
grant select,update on public.school_attendance_permission_requests to authenticated;

create or replace function public.submit_public_attendance_permission_request(
 p_school_id uuid,p_admission text,p_name text,p_permission_type text,
 p_start_date date,p_end_date date,p_reason text,p_evidence_data text default null
) returns jsonb language plpgsql security definer set search_path=public,auth,pg_temp as $$
declare v_learner jsonb; v_id uuid;
begin
 if p_permission_type not in ('absence','late_arrival','early_departure') then raise exception 'Invalid permission type'; end if;
 if p_start_date is null or p_end_date is null or p_end_date<p_start_date or p_end_date>p_start_date+30 then raise exception 'Enter a valid date range (maximum 31 days)'; end if;
 if length(trim(coalesce(p_reason,'')))<5 or length(p_reason)>1200 then raise exception 'Explain the reason in at least 5 characters'; end if;
 if p_evidence_data is not null and (length(p_evidence_data)>2200000 or p_evidence_data not like 'data:image/%') then raise exception 'Evidence must be an image smaller than 1.5 MB'; end if;
 select l.item into v_learner from public.school_state_shared ss
 join public.schools sc on sc.id::text=ss.id and sc.status='active'
 cross join lateral jsonb_array_elements(coalesce(ss.data->'learners','[]'::jsonb)) l(item)
 where sc.id=p_school_id
 and lower(trim(coalesce(l.item->>'adm','')))=lower(trim(p_admission))
 and lower(regexp_replace(trim(coalesce(l.item->>'name','')),'[[:space:]]+',' ','g'))=lower(regexp_replace(trim(p_name),'[[:space:]]+',' ','g'))
 and coalesce(l.item->>'status','')<>'Archived' limit 1;
 if v_learner is null then raise exception 'Learner details could not be verified'; end if;
 insert into public.school_attendance_permission_requests(school_id,learner_id,learner_name,admission_number,class_name,permission_type,start_date,end_date,reason,evidence_data)
 values(p_school_id,v_learner->>'id',v_learner->>'name',v_learner->>'adm',v_learner->>'class',p_permission_type,p_start_date,p_end_date,trim(p_reason),p_evidence_data)
 returning id into v_id;
 return jsonb_build_object('ok',true,'request_id',v_id,'status','pending');
end $$;
revoke all on function public.submit_public_attendance_permission_request(uuid,text,text,text,date,date,text,text) from public;
grant execute on function public.submit_public_attendance_permission_request(uuid,text,text,text,date,date,text,text) to anon,authenticated;

create or replace function public.get_public_attendance_permission_requests(p_school_id uuid,p_admission text,p_name text)
returns jsonb language plpgsql stable security definer set search_path=public,auth,pg_temp as $$
declare v_learner jsonb; v_requests jsonb;
begin
 select l.item into v_learner from public.school_state_shared ss
 join public.schools sc on sc.id::text=ss.id and sc.status='active'
 cross join lateral jsonb_array_elements(coalesce(ss.data->'learners','[]'::jsonb)) l(item)
 where sc.id=p_school_id and lower(trim(coalesce(l.item->>'adm','')))=lower(trim(coalesce(p_admission,'')))
 and lower(regexp_replace(trim(coalesce(l.item->>'name','')),'[[:space:]]+',' ','g'))=lower(regexp_replace(trim(coalesce(p_name,'')),'[[:space:]]+',' ','g'))
 and coalesce(l.item->>'status','')<>'Archived' limit 1;
 if v_learner is null then return '[]'::jsonb; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'permission_type',r.permission_type,'start_date',r.start_date,'end_date',r.end_date,'reason',r.reason,'status',r.status,'review_comment',r.review_comment,'created_at',r.created_at) order by r.created_at desc),'[]'::jsonb)
 into v_requests from public.school_attendance_permission_requests r
 where r.school_id=p_school_id and r.learner_id=v_learner->>'id' and r.created_at>=now()-interval '180 days';
 return v_requests;
end $$;
revoke all on function public.get_public_attendance_permission_requests(uuid,text,text) from public;
grant execute on function public.get_public_attendance_permission_requests(uuid,text,text) to anon,authenticated;

commit;
