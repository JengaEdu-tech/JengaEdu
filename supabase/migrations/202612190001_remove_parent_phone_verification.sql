-- JengaEdu parent public results: remove parent-phone last-four verification.
-- Lookup now uses school + admission number + exact learner full name.
-- Published assessments only are returned.
BEGIN;
DROP FUNCTION IF EXISTS public.get_public_learner_results(uuid, text, text, text);
CREATE OR REPLACE FUNCTION public.get_public_learner_results(
    p_school_id uuid,
    p_admission text,
    p_name text
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_state jsonb;
    v_learner jsonb;
    v_assessments jsonb;
BEGIN

    -- Validate parent details.

    IF p_school_id IS NULL
       OR length(trim(coalesce(p_admission,''))) < 2
       OR length(trim(coalesce(p_name,''))) < 3
    THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message', 'Please provide all required details.'
        );
    END IF;


    -- Verify school.

    IF NOT EXISTS (
        SELECT 1
        FROM public.schools s
        WHERE s.id = p_school_id
          AND lower(s.status::text) = 'active'
    ) THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message', 'School is not available.'
        );
    END IF;


    -- Load school workspace.

    SELECT st.data
    INTO v_state
    FROM public.school_state_shared st
    WHERE st.id = p_school_id::text;

    IF v_state IS NULL
       OR jsonb_typeof(v_state) <> 'object'
    THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message', 'School results are not available.'
        );
    END IF;


    -- Find learner.

    SELECT l.item
    INTO v_learner
    FROM jsonb_array_elements(
        CASE
            WHEN jsonb_typeof(v_state->'learners') = 'array'
            THEN v_state->'learners'
            ELSE '[]'::jsonb
        END
    ) AS l(item)
    WHERE lower(trim(coalesce(l.item->>'adm','')))
          = lower(trim(p_admission))

      AND lower(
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

      AND coalesce(l.item->>'status','Active') <> 'Archived'
    LIMIT 1;


    IF v_learner IS NULL THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message',
            'We could not verify those details. Check them or contact the school.'
        );
    END IF;


    -- Retrieve published assessments.

    SELECT coalesce(
        jsonb_agg(
            jsonb_build_object(

                'id', ex.item->>'id',

                'name', coalesce(
                    ex.item->>'name',
                    ex.item->>'type',
                    'Assessment'
                ),

                'term', coalesce(
                    ex.item->>'term',
                    v_state#>>'{settings,term}',
                    ''
                ),

                'year', coalesce(
                    ex.item->>'year',
                    v_state#>>'{settings,year}',
                    ''
                ),

                'total', coalesce((
                    SELECT sum((m.item->>'mark')::numeric)
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(v_state->'marks') = 'array'
                            THEN v_state->'marks'
                            ELSE '[]'::jsonb
                        END
                    ) m(item)
                    WHERE m.item->>'learner' = v_learner->>'id'
                      AND m.item->>'exam' = ex.item->>'id'
                      AND coalesce(m.item->>'mark','')
                          ~ '^-?[0-9]+(\.[0-9]+)?$'
                ),0),

                'average', coalesce((
                    SELECT avg((m.item->>'mark')::numeric)
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(v_state->'marks') = 'array'
                            THEN v_state->'marks'
                            ELSE '[]'::jsonb
                        END
                    ) m(item)
                    WHERE m.item->>'learner' = v_learner->>'id'
                      AND m.item->>'exam' = ex.item->>'id'
                      AND coalesce(m.item->>'mark','')
                          ~ '^-?[0-9]+(\.[0-9]+)?$'
                ),0),

                'results', coalesce((
                    SELECT jsonb_agg(
                        jsonb_build_object(
                            'subject', m.item->>'subject',

                            'mark',
                            CASE
                                WHEN coalesce(m.item->>'mark','')
                                     ~ '^-?[0-9]+(\.[0-9]+)?$'
                                THEN (m.item->>'mark')::numeric
                                ELSE NULL
                            END,

                            'grade', coalesce((
                                SELECT g.item->>'grade'
                                FROM jsonb_array_elements(
                                    CASE
                                        WHEN jsonb_typeof(
                                            v_state#>'{settings,gradingScale}'
                                        ) = 'array'
                                        THEN v_state#>'{settings,gradingScale}'
                                        ELSE '[]'::jsonb
                                    END
                                ) g(item)
                                WHERE coalesce(m.item->>'mark','')
                                      ~ '^-?[0-9]+(\.[0-9]+)?$'
                                  AND coalesce(g.item->>'min','')
                                      ~ '^-?[0-9]+(\.[0-9]+)?$'
                                  AND coalesce(g.item->>'max','')
                                      ~ '^-?[0-9]+(\.[0-9]+)?$'
                                  AND (m.item->>'mark')::numeric
                                      BETWEEN
                                      (g.item->>'min')::numeric
                                      AND (g.item->>'max')::numeric
                                LIMIT 1
                            ),'—')
                        )
                        ORDER BY m.item->>'subject'
                    )
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(v_state->'marks') = 'array'
                            THEN v_state->'marks'
                            ELSE '[]'::jsonb
                        END
                    ) m(item)
                    WHERE m.item->>'learner' = v_learner->>'id'
                      AND m.item->>'exam' = ex.item->>'id'
                ),'[]'::jsonb),

                'comment',
                coalesce(v_learner->>'teacherReportComment','')
            )
            ORDER BY
                coalesce(ex.item->>'year','') DESC,
                coalesce(ex.item->>'term','') DESC
        ),
        '[]'::jsonb
    )
    INTO v_assessments
    FROM jsonb_array_elements(
        CASE
            WHEN jsonb_typeof(v_state->'exams') = 'array'
            THEN v_state->'exams'
            ELSE '[]'::jsonb
        END
    ) ex(item)

    WHERE lower(coalesce(ex.item->>'publishToParents','false'))
          = 'true'

      AND EXISTS (
          SELECT 1
          FROM jsonb_array_elements(
              CASE
                  WHEN jsonb_typeof(v_state->'marks') = 'array'
                  THEN v_state->'marks'
                  ELSE '[]'::jsonb
              END
          ) m(item)
          WHERE m.item->>'learner' = v_learner->>'id'
            AND m.item->>'exam' = ex.item->>'id'
      );


    -- Return parent results.

    RETURN jsonb_build_object(

        'ok', true,

        'school_name', coalesce(
            v_state#>>'{settings,school}',
            (
                SELECT s.name
                FROM public.schools s
                WHERE s.id = p_school_id
            )
        ),

        'motto',
        coalesce(v_state#>>'{settings,motto}',''),

        'learner',
        jsonb_build_object(
            'name', v_learner->>'name',
            'adm', v_learner->>'adm',
            'class', v_learner->>'class',
            'stream', v_learner->>'stream',
            'photoData', v_learner->>'photoData',
            'assessmentNo', coalesce(v_learner->>'assessmentNo', v_learner->>'assessment'),
            'teacherReportComment', v_learner->>'teacherReportComment'
        ),

        'school_logo', coalesce(v_state#>>'{settings,logoData}', v_state#>>'{settings,logoUrl}', ''),
        'signatures', jsonb_build_object(
            'classTeacher', coalesce(v_state#>>'{settings,signatures,classTeacher}', ''),
            'headteacher', coalesce(v_state#>>'{settings,signatures,headteacher}', ''),
            'bursar', coalesce(v_state#>>'{settings,signatures,bursar}', '')
        ),
        'headteacher_name', coalesce(v_state#>>'{settings,headteacherName}', 'Headteacher'),
        'class_teacher_name', coalesce(v_learner->>'classTeacherName', v_state#>>'{settings,classTeacherName}', 'Class Teacher'),
        'school_designation', coalesce(v_state#>>'{settings,headteacherDesignation}', 'Headteacher'),

        'assessments',
        coalesce(v_assessments,'[]'::jsonb)

    );

END;
$$;

REVOKE ALL ON FUNCTION public.get_public_learner_results(uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_learner_results(uuid, text, text) TO anon, authenticated;
COMMIT;
