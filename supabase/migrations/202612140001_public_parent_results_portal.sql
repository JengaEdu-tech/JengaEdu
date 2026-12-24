
-- ============================================================
-- JENGAEDU PARENT RESULTS PORTAL
-- CORRECTED SCHEMA-ALIGNED MIGRATION
-- Uses actual school_memberships and schools columns.
-- Preserves existing school and learner records.
-- ============================================================

BEGIN;

-- 1. SHARED SCHOOL STATE TABLE

CREATE TABLE IF NOT EXISTS public.school_state_shared (
    id text PRIMARY KEY,
    data jsonb NOT NULL DEFAULT '{}'::jsonb,
    updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.school_state_shared
ENABLE ROW LEVEL SECURITY;


-- 2. MEMBERSHIP VERIFICATION FUNCTION
-- Confirmed database column: school_memberships.status

CREATE OR REPLACE FUNCTION public.jengaedu_parent_member_check(
    p_school_id text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.school_memberships m
        JOIN public.schools s
          ON s.id = m.school_id
        WHERE m.school_id::text = p_school_id
          AND m.user_id = auth.uid()
          AND lower(m.status::text) = 'active'
          AND lower(s.status::text) = 'active'
    );
$$;

REVOKE ALL ON FUNCTION
    public.jengaedu_parent_member_check(text)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    public.jengaedu_parent_member_check(text)
TO authenticated;


-- 3. REMOVE OLD AND PREVIOUSLY CREATED POLICIES

DROP POLICY IF EXISTS jenga_state_select
ON public.school_state_shared;

DROP POLICY IF EXISTS jenga_state_insert
ON public.school_state_shared;

DROP POLICY IF EXISTS jenga_state_update
ON public.school_state_shared;

DROP POLICY IF EXISTS school_state_select_member
ON public.school_state_shared;

DROP POLICY IF EXISTS school_state_insert_member
ON public.school_state_shared;

DROP POLICY IF EXISTS school_state_update_member
ON public.school_state_shared;

DROP POLICY IF EXISTS school_state_shared_select_auth
ON public.school_state_shared;

DROP POLICY IF EXISTS school_state_shared_insert_auth
ON public.school_state_shared;

DROP POLICY IF EXISTS school_state_shared_update_auth
ON public.school_state_shared;

DROP POLICY IF EXISTS jenga_parent_state_select
ON public.school_state_shared;

DROP POLICY IF EXISTS jenga_parent_state_insert
ON public.school_state_shared;

DROP POLICY IF EXISTS jenga_parent_state_update
ON public.school_state_shared;


-- 4. SCHOOL STATE SECURITY POLICIES

CREATE POLICY jenga_parent_state_select
ON public.school_state_shared
FOR SELECT
TO authenticated
USING (
    public.jengaedu_parent_member_check(id)
);

CREATE POLICY jenga_parent_state_insert
ON public.school_state_shared
FOR INSERT
TO authenticated
WITH CHECK (
    public.jengaedu_parent_member_check(id)
);

CREATE POLICY jenga_parent_state_update
ON public.school_state_shared
FOR UPDATE
TO authenticated
USING (
    public.jengaedu_parent_member_check(id)
)
WITH CHECK (
    public.jengaedu_parent_member_check(id)
);

GRANT SELECT, INSERT, UPDATE
ON public.school_state_shared
TO authenticated;


-- 5. PUBLIC SCHOOL SELECTION FUNCTION

CREATE OR REPLACE FUNCTION public.list_public_result_schools()
RETURNS TABLE (
    id uuid,
    name text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT s.id, s.name
    FROM public.schools s
    WHERE lower(s.status::text) = 'active'
      AND EXISTS (
          SELECT 1
          FROM public.school_state_shared st
          WHERE st.id = s.id::text
            AND jsonb_typeof(st.data) = 'object'
      )
    ORDER BY lower(s.name);
$$;

REVOKE ALL ON FUNCTION
    public.list_public_result_schools()
FROM PUBLIC;

GRANT EXECUTE ON FUNCTION
    public.list_public_result_schools()
TO anon, authenticated;


-- 6. PARENT LEARNER RESULTS LOOKUP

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

    -- Validate submitted parent details.

    IF p_school_id IS NULL
       OR length(trim(coalesce(p_admission, ''))) < 2
       OR length(trim(coalesce(p_name, ''))) < 3
       OR coalesce(p_phone_last4, '') !~ '^[0-9]{4}$'
    THEN
        RETURN jsonb_build_object(
            'ok', false,
            'message', 'Please provide all required details.'
        );
    END IF;


    -- Verify that the school exists and is active.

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


    -- Load the selected school's workspace only.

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


    -- Find the learner using admission number and name.

    SELECT l.item
    INTO v_learner
    FROM jsonb_array_elements(
        CASE
            WHEN jsonb_typeof(v_state->'learners') = 'array'
            THEN v_state->'learners'
            ELSE '[]'::jsonb
        END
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


    -- Verify the last four digits of the learner phone field.
    -- Confirm that this field contains the intended parent contact
    -- before enabling public access.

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


    -- Retrieve assessments published to parents.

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
                      AND coalesce(m.item->>'mark', '')
                          ~ '^-?[0-9]+(\.[0-9]+)?$'
                ), 0),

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
                      AND coalesce(m.item->>'mark', '')
                          ~ '^-?[0-9]+(\.[0-9]+)?$'
                ), 0),

                'results', coalesce((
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

                                WHERE coalesce(m.item->>'mark', '')
                                      ~ '^-?[0-9]+(\.[0-9]+)?$'

                                  AND coalesce(g.item->>'min', '')
                                      ~ '^-?[0-9]+(\.[0-9]+)?$'

                                  AND coalesce(g.item->>'max', '')
                                      ~ '^-?[0-9]+(\.[0-9]+)?$'

                                  AND (m.item->>'mark')::numeric
                                      BETWEEN
                                      (g.item->>'min')::numeric
                                      AND (g.item->>'max')::numeric

                                LIMIT 1
                            ), '—')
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

                ), '[]'::jsonb),

                'comment',
                coalesce(v_learner->>'teacherReportComment', '')
            )

            ORDER BY
                coalesce(ex.item->>'year', '') DESC,
                coalesce(ex.item->>'term', '') DESC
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

    WHERE lower(coalesce(ex.item->>'publishToParents', 'false'))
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


    -- Return verified learner results.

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


-- 7. FUNCTION PERMISSIONS

REVOKE ALL ON FUNCTION
    public.get_public_learner_results(uuid, text, text, text)
FROM PUBLIC;

GRANT EXECUTE ON FUNCTION
    public.get_public_learner_results(uuid, text, text, text)
TO anon, authenticated;


COMMIT;

-- ============================================================
-- END OF JENGAEDU PARENT RESULTS PORTAL MIGRATION
-- ============================================================
