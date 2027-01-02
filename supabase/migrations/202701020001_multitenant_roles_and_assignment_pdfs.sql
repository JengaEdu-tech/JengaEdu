-- JengaEdu multi-tenant role enforcement and teacher assignment attachments.
-- Apply after 202701010002_duty_roster_save_reliability.sql.
-- The RPC below retains the existing atomic merge/concurrency checks and adds role-level scope.
BEGIN;

DO $$
DECLARE pol record;
BEGIN
  FOR pol IN SELECT policyname FROM pg_policies
    WHERE schemaname='public' AND tablename='school_state_shared'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.school_state_shared', pol.policyname);
  END LOOP;
END $$;
CREATE POLICY jengaedu_state_select_own_school
ON public.school_state_shared FOR SELECT TO authenticated
USING (public.jengaedu_can_access_school_state(id));
CREATE POLICY jengaedu_state_insert_admin
ON public.school_state_shared FOR INSERT TO authenticated
WITH CHECK (public.is_platform_admin() OR EXISTS (
  SELECT 1 FROM public.school_memberships m JOIN public.schools s ON s.id=m.school_id
  WHERE m.school_id::text=public.school_state_shared.id AND m.user_id=auth.uid() AND m.role='school_admin'
    AND m.status='active' AND s.status='active'
));
REVOKE UPDATE, DELETE ON public.school_state_shared FROM authenticated;
GRANT SELECT, INSERT ON public.school_state_shared TO authenticated;

create or replace function public.apply_school_state_patch(
  p_id text,
  p_patch jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  current_data jsonb;
  next_data jsonb;
  item record;
  row_key text;
  incoming jsonb;
  removed_ids jsonb;
  existing_rows jsonb;
  merged_rows jsonb;
  obj_key text;
  obj_change jsonb;
  field_key text;
  expected_row jsonb;
  current_row jsonb;
  candidate_row jsonb;
  v_role text;
begin
  if auth.uid() is null then
    raise exception using errcode='42501', message='Authentication required';
  end if;
  if p_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception using errcode='42501', message='A valid school workspace ID is required';
  end if;
  select m.role into v_role
    from public.school_memberships m
    join public.schools s on s.id=m.school_id
   where m.school_id=p_id::uuid and m.user_id=auth.uid()
     and m.status='active' and s.status='active'
   limit 1;
  if not public.is_platform_admin() and v_role is null then
    raise exception using errcode='42501', message='You do not have active access to this school';
  end if;
  -- The shared JSONB record contains every school module. Restrict each RPC
  -- patch by role so a bursar cannot change learners, marks, users or settings.
  if not public.is_platform_admin() and v_role in ('bursar','accountant') then
    if exists (select 1 from jsonb_object_keys(coalesce(p_patch->'upserts','{}'::jsonb)) AS keys(key) where key <> 'payments')
       or exists (select 1 from jsonb_object_keys(coalesce(p_patch->'deletes','{}'::jsonb)) AS keys(key) where key <> 'payments')
       or exists (select 1 from jsonb_object_keys(coalesce(p_patch->'expected','{}'::jsonb)) AS keys(key) where key <> 'payments')
       or exists (select 1 from jsonb_object_keys(coalesce(p_patch->'objects','{}'::jsonb)) AS keys(key) where key <> 'fees') then
      raise exception using errcode='42501', message='Bursar access is limited to school fee payments and fee settings';
    end if;
  elsif not public.is_platform_admin() and v_role not in ('school_admin','headteacher','deputy_headteacher') then
    raise exception using errcode='42501', message='This role has read-only access to school records. Teachers can publish assignments through the Parents Website.';
  end if;
  if not public.is_platform_admin() and not (case
    when p_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then public.has_school_role(p_id::uuid,array['school_admin','headteacher','deputy_headteacher','teacher','bursar','accountant','librarian','support_staff','staff'])
    else false end) then
    raise exception using errcode='42501', message='You do not have active write access to this school workspace';
  end if;
  if jsonb_typeof(p_patch) <> 'object' then
    raise exception using errcode='22023', message='Invalid change set';
  end if;

  select data into current_data
    from public.school_state_shared
   where id=p_id
   for update;
  if current_data is null then
    raise exception using errcode='P0002', message='School shared record not found';
  end if;
  next_data := current_data;

  -- dutyRosters is an approved school-state collection and is protected by the same checks.
  -- Optimistic concurrency check: every changed/deleted row carries the exact
  -- version seen by the editor. Compare while holding the school row lock.
  -- A mismatch aborts the whole transaction with SQLSTATE 40001; no part of
  -- the patch is committed, so a stale teacher cannot erase a newer edit.
  for row_key in select jsonb_object_keys(coalesce(p_patch->'expected','{}'::jsonb))
  loop
    if row_key not in ('learners','teachers','teacherLoads','payments','marks','attendance','timetable','exams','audit','academicPeriods','questionPapers','questionBank','capitationTransactions','bomBudgets','mealRecords','alumni','certificates','notificationLog','bookCategories','bookCatalogue','bookPurchases','classBookInventory','bookIssues','inventoryTransactions','stationeryCategories','stationeryItems','stationeryPurchases','stationeryIssuance','suppliers','stockAdjustments','reorderLevels','schoolWorkers','schoolExpenses','sponsorRecords','sportsEvents','sportsEntries','sportsBudgets','sportsCertificates','dutyRosters') then
      raise exception using errcode='22023', message='Unsupported conflict-check collection';
    end if;
    for item in select key,value from jsonb_each(coalesce(p_patch->'expected'->row_key,'{}'::jsonb))
    loop
      expected_row := item.value;
      if expected_row = 'null'::jsonb then expected_row := null; end if;
      candidate_row := expected_row;
      if candidate_row is null then
        select n.value into candidate_row
          from jsonb_array_elements(coalesce(p_patch->'upserts'->row_key,'[]'::jsonb)) n(value)
         where n.value->>'id'=item.key
         limit 1;
      end if;
      current_row := null;
      select r.value into current_row
        from jsonb_array_elements(coalesce(current_data->row_key,'[]'::jsonb)) r(value)
       where r.value->>'id'=item.key
          or (row_key='marks' and candidate_row is not null
              and r.value->>'learner'=candidate_row->>'learner'
              and r.value->>'exam'=candidate_row->>'exam'
              and r.value->>'subject'=candidate_row->>'subject')
       limit 1;
      if expected_row is null then
        if current_row is not null and current_row is distinct from candidate_row then
          raise exception using errcode='40001', message='Record conflict: another staff member has already created this record. Refresh and review before saving.';
        end if;
      elsif current_row is distinct from expected_row then
        raise exception using errcode='40001', message='Record conflict: another staff member changed or removed this record. Refresh and review before saving.';
      end if;
    end loop;
  end loop;

  -- Apply deletions first, then upserts. Marks are uniquely identified by
  -- learner + assessment + subject, even if two clients generated different IDs.
  for row_key in select jsonb_object_keys(coalesce(p_patch->'deletes','{}'::jsonb))
  loop
    if row_key not in ('learners','teachers','teacherLoads','payments','marks','attendance','timetable','exams','audit','academicPeriods','questionPapers','questionBank','capitationTransactions','bomBudgets','mealRecords','alumni','certificates','notificationLog','bookCategories','bookCatalogue','bookPurchases','classBookInventory','bookIssues','inventoryTransactions','stationeryCategories','stationeryItems','stationeryPurchases','stationeryIssuance','suppliers','stockAdjustments','reorderLevels','schoolWorkers','schoolExpenses','sponsorRecords','sportsEvents','sportsEntries','sportsBudgets','sportsCertificates','dutyRosters') then
      raise exception using errcode='22023', message='Unsupported record collection';
    end if;
    removed_ids := coalesce(p_patch->'deletes'->row_key,'[]'::jsonb);
    select coalesce(jsonb_agg(r.value order by r.ordinality),'[]'::jsonb)
      into merged_rows
      from jsonb_array_elements(coalesce(next_data->row_key,'[]'::jsonb)) with ordinality r(value,ordinality)
     where not exists (
       select 1 from jsonb_array_elements_text(removed_ids) d(id)
       where d.id = r.value->>'id'
     );
    next_data := jsonb_set(next_data,array[row_key],merged_rows,true);
  end loop;

  for row_key in select jsonb_object_keys(coalesce(p_patch->'upserts','{}'::jsonb))
  loop
    if row_key not in ('learners','teachers','teacherLoads','payments','marks','attendance','timetable','exams','audit','academicPeriods','questionPapers','questionBank','capitationTransactions','bomBudgets','mealRecords','alumni','certificates','notificationLog','bookCategories','bookCatalogue','bookPurchases','classBookInventory','bookIssues','inventoryTransactions','stationeryCategories','stationeryItems','stationeryPurchases','stationeryIssuance','suppliers','stockAdjustments','reorderLevels','schoolWorkers','schoolExpenses','sponsorRecords','sportsEvents','sportsEntries','sportsBudgets','sportsCertificates','dutyRosters') then
      raise exception using errcode='22023', message='Unsupported record collection';
    end if;
    incoming := coalesce(p_patch->'upserts'->row_key,'[]'::jsonb);
    if jsonb_typeof(incoming) <> 'array' then
      raise exception using errcode='22023', message='Record changes must be arrays';
    end if;

    if row_key='learners' then
      -- Enforce admission-number uniqueness for newly inserted/changed learners.
      if exists (
        select 1
          from jsonb_array_elements(incoming) n(value)
          join jsonb_array_elements(coalesce(next_data->'learners','[]'::jsonb)) prior_row(value)
            on upper(trim(prior_row.value->>'adm'))=upper(trim(n.value->>'adm'))
           and prior_row.value->>'id' <> n.value->>'id'
      ) or exists (
        select 1
          from jsonb_array_elements(incoming) n(value)
         where nullif(trim(n.value->>'adm'),'') is not null
         group by upper(trim(n.value->>'adm'))
        having count(*) > 1
      ) then
        raise exception using errcode='23505', message='Admission number already exists';
      end if;
    elsif row_key='payments' then
      if exists (
        select 1
          from jsonb_array_elements(incoming) n(value)
          join jsonb_array_elements(coalesce(next_data->'payments','[]'::jsonb)) prior_payment(value)
            on lower(trim(prior_payment.value->>'receipt'))=lower(trim(n.value->>'receipt'))
           and prior_payment.value->>'id' <> n.value->>'id'
         where nullif(trim(n.value->>'receipt'),'') is not null
      ) or exists (
        select 1 from jsonb_array_elements(incoming) n(value)
         where nullif(trim(n.value->>'receipt'),'') is not null
         group by lower(trim(n.value->>'receipt'))
        having count(*) > 1
      ) then
        raise exception using errcode='23505', message='Duplicate fee receipt/reference number';
      end if;
    elsif row_key='sportsEntries' then
      -- Prevent the same learner being registered twice for one event stage/category,
      -- including two devices submitting at nearly the same time.
      if exists (
        select 1
          from jsonb_array_elements(incoming) n(value)
          join jsonb_array_elements(coalesce(next_data->'sportsEntries','[]'::jsonb)) prior_entry(value)
            on prior_entry.value->>'eventId'=n.value->>'eventId'
           and prior_entry.value->>'learnerId'=n.value->>'learnerId'
           and lower(trim(prior_entry.value->>'stage'))=lower(trim(n.value->>'stage'))
           and lower(trim(prior_entry.value->>'category'))=lower(trim(n.value->>'category'))
           and prior_entry.value->>'id' <> n.value->>'id'
         where nullif(n.value->>'eventId','') is not null
           and nullif(n.value->>'learnerId','') is not null
      ) or exists (
        select 1 from jsonb_array_elements(incoming) n(value)
         where nullif(n.value->>'eventId','') is not null
           and nullif(n.value->>'learnerId','') is not null
         group by n.value->>'eventId',n.value->>'learnerId',lower(trim(n.value->>'stage')),lower(trim(n.value->>'category'))
        having count(*) > 1
      ) then
        raise exception using errcode='23505', message='Learner is already registered for this competition stage and category';
      end if;
    end if;

    select coalesce(jsonb_agg(r.value order by r.ordinality),'[]'::jsonb)
      into existing_rows
      from jsonb_array_elements(coalesce(next_data->row_key,'[]'::jsonb)) with ordinality r(value,ordinality)
     where not exists (
       select 1 from jsonb_array_elements(incoming) n(value)
        where n.value->>'id'=r.value->>'id'
           or (row_key='marks'
               and n.value->>'learner'=r.value->>'learner'
               and n.value->>'exam'=r.value->>'exam'
               and n.value->>'subject'=r.value->>'subject')
     );
    merged_rows := existing_rows || incoming;
    next_data := jsonb_set(next_data,array[row_key],merged_rows,true);
  end loop;

  -- Merge changed object properties, preserving concurrent changes to other keys.
  for obj_key in select jsonb_object_keys(coalesce(p_patch->'objects','{}'::jsonb))
  loop
    if obj_key not in ('settings','fees','subjectConfigs','timetableMeta','dutyEligibility','dutySettings') then
      raise exception using errcode='22023', message='Unsupported school settings object';
    end if;
    obj_change := p_patch->'objects'->obj_key;
    if obj_change ? 'replace' then
      next_data := jsonb_set(next_data,array[obj_key],obj_change->'replace',true);
    else
      if jsonb_typeof(next_data->obj_key) <> 'object' or next_data->obj_key is null then
        next_data := jsonb_set(next_data,array[obj_key],'{}'::jsonb,true);
      end if;
      for field_key in select jsonb_array_elements_text(coalesce(obj_change->'remove','[]'::jsonb))
      loop
        next_data := next_data #- array[obj_key,field_key];
      end loop;
      for item in select key,value from jsonb_each(coalesce(obj_change->'set','{}'::jsonb))
      loop
        next_data := jsonb_set(next_data,array[obj_key,item.key],item.value,true);
      end loop;
    end if;
  end loop;

  update public.school_state_shared
     set data=next_data, updated_at=clock_timestamp()
   where id=p_id;

  return jsonb_build_object(
    'data',next_data,
    'updated_at',(select updated_at from public.school_state_shared where id=p_id)
  );
end;
$$;

revoke all on function public.apply_school_state_patch(text,jsonb) from public,anon;
grant execute on function public.apply_school_state_patch(text,jsonb) to authenticated;
-- Legacy global-role lookup is no longer an authorization source. All V5
-- authorization uses has_school_role(school_id, roles) instead.
revoke all on function public.current_school_role() from public,anon,authenticated;


REVOKE ALL ON FUNCTION public.apply_school_state_patch(text,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.apply_school_state_patch(text,jsonb) TO authenticated;

-- Assignment publication is a teacher/admin task; other staff can read publications.
DROP POLICY IF EXISTS jenga_parent_publications_staff_insert ON public.parent_portal_publications;
DROP POLICY IF EXISTS jenga_parent_publications_staff_update ON public.parent_portal_publications;
DROP POLICY IF EXISTS jenga_parent_publications_staff_delete ON public.parent_portal_publications;
CREATE POLICY jenga_parent_publications_staff_insert
ON public.parent_portal_publications FOR INSERT TO authenticated
WITH CHECK (public.has_school_role(school_id, ARRAY['school_admin','headteacher','deputy_headteacher','teacher']));
CREATE POLICY jenga_parent_publications_staff_update
ON public.parent_portal_publications FOR UPDATE TO authenticated
USING (public.has_school_role(school_id, ARRAY['school_admin','headteacher','deputy_headteacher','teacher']))
WITH CHECK (public.has_school_role(school_id, ARRAY['school_admin','headteacher','deputy_headteacher','teacher']));
CREATE POLICY jenga_parent_publications_staff_delete
ON public.parent_portal_publications FOR DELETE TO authenticated
USING (public.has_school_role(school_id, ARRAY['school_admin','headteacher','deputy_headteacher']));

-- Public bucket is used only for parent-facing assignment PDFs. Object names include
-- a school UUID and random publication UUID; authenticated uploads are teacher/admin only.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('jenga-assignment-pdfs','jenga-assignment-pdfs',true,10485760,ARRAY['application/pdf'])
ON CONFLICT (id) DO UPDATE SET public=true, file_size_limit=10485760, allowed_mime_types=ARRAY['application/pdf'];
DROP POLICY IF EXISTS jenga_assignment_pdf_teacher_upload ON storage.objects;
CREATE POLICY jenga_assignment_pdf_teacher_upload ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (bucket_id='jenga-assignment-pdfs'
 AND (storage.foldername(name))[1] = (SELECT m.school_id::text FROM public.school_memberships m WHERE m.user_id=auth.uid() AND m.status='active' AND m.role IN ('school_admin','headteacher','deputy_headteacher','teacher') LIMIT 1));
DROP POLICY IF EXISTS jenga_assignment_pdf_teacher_update ON storage.objects;
CREATE POLICY jenga_assignment_pdf_teacher_update ON storage.objects
FOR UPDATE TO authenticated
USING (bucket_id='jenga-assignment-pdfs'
 AND (storage.foldername(name))[1] = (SELECT m.school_id::text FROM public.school_memberships m WHERE m.user_id=auth.uid() AND m.status='active' AND m.role IN ('school_admin','headteacher','deputy_headteacher','teacher') LIMIT 1))
WITH CHECK (bucket_id='jenga-assignment-pdfs'
 AND (storage.foldername(name))[1] = (SELECT m.school_id::text FROM public.school_memberships m WHERE m.user_id=auth.uid() AND m.status='active' AND m.role IN ('school_admin','headteacher','deputy_headteacher','teacher') LIMIT 1));

COMMIT;
