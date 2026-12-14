
-- JengaEdu Public Parent Results Portal
-- Corrected SQL migration
-- Preserves existing school and learner records.

create or replace function public.list_public_result_schools()
returns table(id uuid, name text)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select sc.id, sc.name
  from public.schools sc
  where sc.status = 'active'
    and exists (
      select 1
      from public.school_state_shared st
      where st.id = sc.id::text
    )
  order by lower(sc.name);
$$;

revoke all on function public.list_public_result_schools() from public;
grant execute on function public.list_public_result_schools()
to anon, authenticated;


create or replace function public.get_public_learner_results(
  p_school_id uuid,
  p_admission text,
  p_name text,
  p_phone_last4 text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_state jsonb;
  v_learner jsonb;
  v_assessments jsonb;
  v_phone text;
begin

  if p_school_id is null
     or coalesce(length(trim(p_admission)),0) < 2
     or coalesce(length(trim(p_name)),0) < 3
     or coalesce(p_phone_last4,'') !~ '^[0-9]{4}$' then

    return jsonb_build_object(
      'ok', false,
      'message', 'Please provide all required details.'
    );
  end if;

  if not exists (
    select 1
    from public.schools sc
    where sc.id = p_school_id
      and sc.status = 'active'
  ) then

    return jsonb_build_object(
      'ok', false,
      'message', 'School is not available.'
    );
  end if;

  select st.data
  into v_state
  from public.school_state_shared st
  where st.id = p_school_id::text;

  if v_state is null then
    return jsonb_build_object(
      'ok', false,
      'message', 'School results are not available.'
    );
  end if;

  select l.item
  into v_learner
  from jsonb_array_elements(
    coalesce(v_state->'learners','[]'::jsonb)
  ) as l(item)
  where lower(trim(coalesce(l.item->>'adm','')))
        = lower(trim(p_admission))
    and lower(
      regexp_replace(
        trim(coalesce(l.item->>'name','')),
        '\s+', ' ', 'g'
      )
    ) = lower(
      regexp_replace(
        trim(p_name),
        '\s+', ' ', 'g'
      )
    )
    and coalesce(l.item->>'status','Active') <> 'Archived'
  limit 1;

  if v_learner is null then
    return jsonb_build_object(
      'ok', false,
      'message', 'We could not verify those details. Check them or contact the school.'
    );
  end if;

  v_phone := regexp_replace(
    coalesce(v_learner->>'phone',''),
    '\D', '', 'g'
  );

  if length(v_phone) < 4
     or right(v_phone,4) <> p_phone_last4 then

    return jsonb_build_object(
      'ok', false,
      'message', 'We could not verify those details. Check them or contact the school.'
    );
  end if;

  select
    coalesce(
      jsonb_agg(
        jsonb_build_object(

          'id', ex.item->>'id',

          'name',
          coalesce(
            ex.item->>'name',
            ex.item->>'type',
            'Assessment'
          ),

          'term',
          coalesce(
            ex.item->>'term',
            v_state#>>'{settings,term}',
            ''
          ),

          'year',
          coalesce(
            ex.item->>'year',
            v_state#>>'{settings,year}',
            ''
          ),

          'total',
          coalesce(
            (
              select sum((m.item->>'mark')::numeric)
              from jsonb_array_elements(
                coalesce(v_state->'marks','[]'::jsonb)
              ) m(item)
              where m.item->>'learner' = v_learner->>'id'
                and m.item->>'exam' = ex.item->>'id'
                and coalesce(m.item->>'mark','')
                    ~ '^-?[0-9]+(\.[0-9]+)?$'
            ),
            0
          ),

          'average',
          coalesce(
            (
              select avg((m.item->>'mark')::numeric)
              from jsonb_array_elements(
                coalesce(v_state->'marks','[]'::jsonb)
              ) m(item)
              where m.item->>'learner' = v_learner->>'id'
                and m.item->>'exam' = ex.item->>'id'
                and coalesce(m.item->>'mark','')
                    ~ '^-?[0-9]+(\.[0-9]+)?$'
            ),
            0
          ),

          'results',
          coalesce(
            (
              select jsonb_agg(
                jsonb_build_object(
                  'subject', m.item->>'subject',

                  'mark',
                  case
                    when coalesce(m.item->>'mark','')
                         ~ '^-?[0-9]+(\.[0-9]+)?$'
                    then (m.item->>'mark')::numeric
                    else null
                  end,

                  'grade',
                  case
                    when coalesce(m.item->>'mark','')
                         ~ '^-?[0-9]+(\.[0-9]+)?$'
                    then coalesce(
                      (
                        select g.item->>'grade'
                        from jsonb_array_elements(
                          coalesce(
                            v_state#>'{settings,gradingScale}',
                            '[]'::jsonb
                          )
                        ) g(item)
                        where (m.item->>'mark')::numeric
                              between
                              (g.item->>'min')::numeric
                              and
                              (g.item->>'max')::numeric
                        limit 1
                      ),
                      '—'
                    )
                    else '—'
                  end
                )
                order by m.item->>'subject'
              )
              from jsonb_array_elements(
                coalesce(v_state->'marks','[]'::jsonb)
              ) m(item)
              where m.item->>'learner' = v_learner->>'id'
                and m.item->>'exam' = ex.item->>'id'
            ),
            '[]'::jsonb
          ),

          'comment',
          coalesce(
            v_learner->>'teacherReportComment',
            ''
          )
        )
        order by
          coalesce(ex.item->>'year','') desc,
          coalesce(ex.item->>'term','') desc
      ),
      '[]'::jsonb
    )
  into v_assessments
  from jsonb_array_elements(
    coalesce(v_state->'exams','[]'::jsonb)
  ) ex(item)
  where coalesce(
    ex.item->>'publishToParents',
    'false'
  ) = 'true'
    and exists (
      select 1
      from jsonb_array_elements(
        coalesce(v_state->'marks','[]'::jsonb)
      ) m(item)
      where m.item->>'learner' = v_learner->>'id'
        and m.item->>'exam' = ex.item->>'id'
    );

  return jsonb_build_object(

    'ok', true,

    'school_name',
    coalesce(
      v_state#>>'{settings,school}',
      (
        select name
        from public.schools
        where id = p_school_id
      )
    ),

    'motto',
    coalesce(v_state#>>'{settings,motto}',''),

    'learner',
    jsonb_build_object(
      'name', v_learner->>'name',
      'adm', v_learner->>'adm',
      'class', v_learner->>'class',
      'stream', v_learner->>'stream'
    ),

    'assessments',
    coalesce(v_assessments,'[]'::jsonb)

  );

end;
$$;

revoke all on function public.get_public_learner_results(
  uuid, text, text, text
) from public;

grant execute on function public.get_public_learner_results(
  uuid, text, text, text
) to anon, authenticated;
