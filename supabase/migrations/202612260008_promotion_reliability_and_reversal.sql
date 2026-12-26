-- JengaEdu promotion reliability repair: include learnerPromotions in the atomic patch allowlist.
-- This fixes the promotion save failure caused by the collection being omitted from the RPC.
-- Reapplies the concurrency-safe patch RPC and remains safe to run repeatedly.
-- Add optimistic per-record conflict detection to the sports-aware school patch RPC.
-- Apply after 202612250002_sports_competition_reliability.sql.
-- New clients include expected base rows; stale edits/deletes are rejected instead of
-- silently overwriting another teacher's newer work. Older clients remain compatible.
-- The RPC still checks the signed-in user's active role for p_id; no client-side
-- schoolId field is treated as an authorization boundary.
create or replace function public.apply_school_state_patch(
  p_id text,
  p_patch jsonb
)
returns jsonb
language plpgsql
security invoker
set search_path = public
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
begin
  if auth.uid() is null then
    raise exception using errcode='42501', message='Authentication required';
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

  -- Optimistic concurrency check: every changed/deleted row carries the exact
  -- version seen by the editor. Compare while holding the school row lock.
  -- A mismatch aborts the whole transaction with SQLSTATE 40001; no part of
  -- the patch is committed, so a stale teacher cannot erase a newer edit.
  for row_key in select jsonb_object_keys(coalesce(p_patch->'expected','{}'::jsonb))
  loop
    if row_key not in ('learners','learnerPromotions','teachers','teacherLoads','payments','marks','attendance','timetable','exams','audit','academicPeriods','questionPapers','questionBank','capitationTransactions','bomBudgets','mealRecords','alumni','certificates','notificationLog','bookCategories','bookCatalogue','bookPurchases','classBookInventory','bookIssues','inventoryTransactions','stationeryCategories','stationeryItems','stationeryPurchases','stationeryIssuance','suppliers','stockAdjustments','reorderLevels','schoolWorkers','schoolExpenses','sponsorRecords','sportsEvents','sportsEntries','sportsBudgets','sportsCertificates') then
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
    if row_key not in ('learners','learnerPromotions','teachers','teacherLoads','payments','marks','attendance','timetable','exams','audit','academicPeriods','questionPapers','questionBank','capitationTransactions','bomBudgets','mealRecords','alumni','certificates','notificationLog','bookCategories','bookCatalogue','bookPurchases','classBookInventory','bookIssues','inventoryTransactions','stationeryCategories','stationeryItems','stationeryPurchases','stationeryIssuance','suppliers','stockAdjustments','reorderLevels','schoolWorkers','schoolExpenses','sponsorRecords','sportsEvents','sportsEntries','sportsBudgets','sportsCertificates') then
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
    if row_key not in ('learners','learnerPromotions','teachers','teacherLoads','payments','marks','attendance','timetable','exams','audit','academicPeriods','questionPapers','questionBank','capitationTransactions','bomBudgets','mealRecords','alumni','certificates','notificationLog','bookCategories','bookCatalogue','bookPurchases','classBookInventory','bookIssues','inventoryTransactions','stationeryCategories','stationeryItems','stationeryPurchases','stationeryIssuance','suppliers','stockAdjustments','reorderLevels','schoolWorkers','schoolExpenses','sponsorRecords','sportsEvents','sportsEntries','sportsBudgets','sportsCertificates') then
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
    if obj_key not in ('settings','fees','subjectConfigs','timetableMeta') then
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

