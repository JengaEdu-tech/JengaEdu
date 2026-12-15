
-- JENGAEDU PUBLIC PARENT RESULTS PORTAL
-- ENUM-safe corrected migration
-- Preserves existing school and learner records.

CREATE OR REPLACE FUNCTION public.list_public_result_schools()
RETURNS TABLE(id uuid, name text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT sc.id, sc.name
    FROM public.schools sc
    WHERE lower(sc.status::text) = 'active'
      AND EXISTS (
          SELECT 1
          FROM public.school_state_shared st
          WHERE st.id = sc.id::text
      )
    ORDER BY lower(sc.name);
$$;

REVOKE ALL ON FUNCTION public.list_public_result_schools()
FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.list_public_result_schools()
TO anon, authenticated;


CREATE OR REPLACE FUNCTION public.get_public_learner_results(
    p_school_id uuid,
    p_admission text,
    p_name text,
    p_phone_last4 text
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
    v_phone text;
BEGIN

    IF p_school_id IS NULL
       OR coalesce(length(trim(p_admission)), 0) < 2
       OR coalesce(length(trim(p_name)), 0) < 3
       OR coalesce(p_phone_last4, '') !~ '^[0-9]{4}$'
    THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message', 'Please provide all required details.'
        );
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.schools sc
        WHERE sc.id = p_school_id
          AND lower(sc.status::text) = 'active'
    ) THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message', 'School is not available.'
        );
    END IF;

    SELECT st.data
    INTO v_state
    FROM public.school_state_shared st
    WHERE st.id = p_school_id::text;

    IF v_state IS NULL THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message', 'School results are not available.'
        );
    END IF;

    SELECT l.item
    INTO v_learner
    FROM jsonb_array_elements(
        coalesce(v_state->'learners', '[]'::jsonb)
    ) AS l(item)
    WHERE lower(trim(coalesce(l.item->>'adm', '')))
          = lower(trim(p_admission))
      AND lower(
          regexp_replace(
              trim(coalesce(l.item->>'name', '')),
              '\s+', ' ', 'g'
          )
      ) = lower(
          regexp_replace(
              trim(p_name),
              '\s+', ' ', 'g'
          )
      )
      AND coalesce(l.item->>'status', 'Active') <> 'Archived'
    LIMIT 1;

    IF v_learner IS NULL THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message',
            'We could not verify those details. Check them or contact the school.'
        );
    END IF;

    v_phone := regexp_replace(
        coalesce(v_learner->>'phone', ''),
        '\D', '', 'g'
    );

    IF length(v_phone) < 4
       OR right(v_phone, 4) <> p_phone_last4
    THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message',
            'We could not verify those details. Check them or contact the school.'
        );
    END IF;

    SELECT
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
                            SELECT sum((m.item->>'mark')::numeric)
                            FROM jsonb_array_elements(
                                coalesce(v_state->'marks', '[]'::jsonb)
                            ) m(item)
                            WHERE m.item->>'learner' = v_learner->>'id'
                              AND m.item->>'exam' = ex.item->>'id'
                              AND coalesce(m.item->>'mark', '')
                                  ~ '^-?[0-9]+(\.[0-9]+)?$'
                        ),
                        0
                    ),

                    'average',
                    coalesce(
                        (
                            SELECT avg((m.item->>'mark')::numeric)
                            FROM jsonb_array_elements(
                                coalesce(v_state->'marks', '[]'::jsonb)
                            ) m(item)
                            WHERE m.item->>'learner' = v_learner->>'id'
                              AND m.item->>'exam' = ex.item->>'id'
                              AND coalesce(m.item->>'mark', '')
                                  ~ '^-?[0-9]+(\.[0-9]+)?$'
                        ),
                        0
                    ),

                    'results',
                    coalesce(
                        (
                            SELECT jsonb_agg(
                                jsonb_build_object(
                                    'subject', m.item->>'subject',

                                    'mark',
                                    CASE
                                        WHEN coalesce(m.item->>'mark', '')
                                             ~ '^-?[0-9]+(\.[0-9]+)?$'
                                        THEN (m.item->>'mark')::numeric
                                        ELSE NULL
                                    END,

                                    'grade',
                                    CASE
                                        WHEN coalesce(m.item->>'mark', '')
                                             ~ '^-?[0-9]+(\.[0-9]+)?$'
                                        THEN coalesce(
                                            (
                                                SELECT g.item->>'grade'
                                                FROM jsonb_array_elements(
                                                    coalesce(
                                                        v_state#>'{settings,gradingScale}',
                                                        '[]'::jsonb
                                                    )
                                                ) g(item)
                                                WHERE
                                                    (m.item->>'mark')::numeric
                                                    BETWEEN
                                                    (g.item->>'min')::numeric
                                                    AND
                                                    (g.item->>'max')::numeric
                                                LIMIT 1
                                            ),
                                            '—'
                                        )
                                        ELSE '—'
                                    END
                                )
                                ORDER BY m.item->>'subject'
                            )
                            FROM jsonb_array_elements(
                                coalesce(v_state->'marks', '[]'::jsonb)
                            ) m(item)
                            WHERE m.item->>'learner' = v_learner->>'id'
                              AND m.item->>'exam' = ex.item->>'id'
                        ),
                        '[]'::jsonb
                    ),

                    'comment',
                    coalesce(
                        v_learner->>'teacherReportComment',
                        ''
                    )
                )
                ORDER BY
                    coalesce(ex.item->>'year', '') DESC,
                    coalesce(ex.item->>'term', '') DESC
            ),
            '[]'::jsonb
        )
    INTO v_assessments
    FROM jsonb_array_elements(
        coalesce(v_state->'exams', '[]'::jsonb)
    ) ex(item)
    WHERE coalesce(
        ex.item->>'publishToParents',
        'false'
    ) = 'true'
      AND EXISTS (
          SELECT 1
          FROM jsonb_array_elements(
              coalesce(v_state->'marks', '[]'::jsonb)
          ) m(item)
          WHERE m.item->>'learner' = v_learner->>'id'
            AND m.item->>'exam' = ex.item->>'id'
      );

    RETURN jsonb_build_object(
        'ok', true,

        'school_name',
        coalesce(
            v_state#>>'{settings,school}',
            (
                SELECT name
                FROM public.schools
                WHERE id = p_school_id
            )
        ),

        'motto',
        coalesce(v_state#>>'{settings,motto}', ''),

        'learner',
        jsonb_build_object(
            'name', v_learner->>'name',
            'adm', v_learner->>'adm',
            'class', v_learner->>'class',
            'stream', v_learner->>'stream'
        ),

        'assessments',
        coalesce(v_assessments, '[]'::jsonb)
    );

END;
$$;

REVOKE ALL ON FUNCTION public.get_public_learner_results(
    uuid, text, text, text
) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.get_public_learner_results(
    uuid, text, text, text
) TO anon, authenticated;
