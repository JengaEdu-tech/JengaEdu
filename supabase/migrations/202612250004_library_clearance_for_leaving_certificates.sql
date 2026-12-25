-- JengaEdu V9: prevent issuing a leaving certificate while the learner has
-- unreturned library books. This is enforced inside the database RPC as well
-- as in the browser so a modified client cannot bypass the clearance rule.
begin;

create or replace function public.issue_leaving_certificate(p_school_id uuid,p_certificate jsonb)
returns jsonb
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare
  c jsonb;
  saved_at timestamptz;
  open_book_count integer := 0;
  school_book_issues jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.has_school_role(p_school_id,array['school_admin','headteacher']) then
    raise exception using errcode='42501',message='Only this school''s administrator or headteacher may issue certificates';
  end if;

  if p_certificate is null
     or nullif(trim(p_certificate->>'certificateNo'),'') is null
     or nullif(trim(p_certificate->>'learnerId'),'') is null
     or nullif(trim(p_certificate->>'learnerName'),'') is null
     or nullif(trim(p_certificate->>'leavingDate'),'') is null then
    raise exception using errcode='22023',message='Certificate payload is incomplete';
  end if;

  select case when jsonb_typeof(data->'bookIssues')='array' then data->'bookIssues' else '[]'::jsonb end
    into school_book_issues
    from public.school_state_shared
   where id=p_school_id::text;

  select count(*)::integer into open_book_count
    from jsonb_array_elements(coalesce(school_book_issues,'[]'::jsonb)) as issue
   where lower(trim(coalesce(issue->>'status','')))='issued'
     and (
       (nullif(trim(coalesce(p_certificate->>'admissionNumber','')),'') is not null
        and lower(trim(coalesce(issue->>'admission','')))=lower(trim(p_certificate->>'admissionNumber')))
       or
       (nullif(trim(coalesce(issue->>'learnerId','')),'') is not null
        and issue->>'learnerId'=p_certificate->>'learnerId')
     );

  if open_book_count > 0 then
    raise exception using errcode='23514',
      message=format('Leaving certificate blocked: learner has %s unreturned library book(s). Record the returns first.',open_book_count);
  end if;

  c:=p_certificate||jsonb_build_object('issuedByUserId',auth.uid()::text,'issueDate',clock_timestamp());
  insert into public.certificate_issues(id,school_id,certificate_no,learner_id,learner_name,admission_number,level,issue_date,issued_by,payload)
  values(c->>'id',p_school_id,upper(c->>'certificateNo'),c->>'learnerId',c->>'learnerName',coalesce(c->>'admissionNumber',''),coalesce(c->>'level',''),(c->>'issueDate')::timestamptz,auth.uid(),c);

  update public.school_state_shared
     set data=jsonb_set(data,'{certificates}',coalesce(data->'certificates','[]'::jsonb)||jsonb_build_array(c),true),
         updated_at=clock_timestamp()
   where id=p_school_id::text
   returning updated_at into saved_at;

  if saved_at is null then
    raise exception using errcode='P0002',message='School shared record not found';
  end if;

  return jsonb_build_object('certificate',c,'updated_at',saved_at);
end;
$$;

revoke all on function public.issue_leaving_certificate(uuid,jsonb) from public,anon;
grant execute on function public.issue_leaving_certificate(uuid,jsonb) to authenticated;

commit;
