-- JengaEdu Parent Results Portal: teacher directory and class-specific timetable publications.
-- Safe additive migration. Existing learner, school and publication records are preserved.
-- Apply after 202612260007_parents_website_publications_and_fee_statements.sql.
BEGIN;

CREATE OR REPLACE FUNCTION public.get_public_parent_publications(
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
  v_learner_id text;
  v_learner_class text;
  v_items jsonb;
BEGIN
  IF p_school_id IS NULL
     OR length(trim(coalesce(p_admission,''))) < 2
     OR length(trim(coalesce(p_name,''))) < 3 THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT st.data INTO v_state
  FROM public.school_state_shared st
  WHERE st.id = p_school_id::text;

  IF v_state IS NULL THEN RETURN '[]'::jsonb; END IF;

  SELECT l.item INTO v_learner
  FROM jsonb_array_elements(
    CASE WHEN jsonb_typeof(v_state->'learners') = 'array'
      THEN v_state->'learners' ELSE '[]'::jsonb END
  ) AS l(item)
  WHERE lower(btrim(coalesce(l.item->>'adm',''))) = lower(btrim(coalesce(p_admission,'')))
    AND lower(regexp_replace(btrim(coalesce(l.item->>'name','')), '\s+', ' ', 'g'))
      = lower(regexp_replace(btrim(coalesce(p_name,'')), '\s+', ' ', 'g'))
    AND coalesce(l.item->>'status','') NOT IN ('Archived','Deleted','Alumni')
  LIMIT 1;

  IF v_learner IS NULL THEN RETURN '[]'::jsonb; END IF;

  v_learner_id := v_learner->>'id';
  v_learner_class := lower(btrim(coalesce(v_learner->>'class','')));

  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', p.id,
        'publication_type', p.publication_type,
        'title', p.title,
        'summary', p.summary,
        'document_html', p.document_html,
        'content', p.content,
        'published_at', p.published_at
      ) ORDER BY p.published_at DESC NULLS LAST, p.created_at DESC
    ), '[]'::jsonb
  ) INTO v_items
  FROM public.parent_portal_publications p
  WHERE p.school_id = p_school_id
    AND p.is_published = true
    AND (p.learner_id IS NULL OR p.learner_id = v_learner_id)
    -- Class timetable publications are visible only to learners in that exact class/stream.
    AND (
      p.publication_type NOT IN ('class_timetable','teacher_contacts')
      OR lower(btrim(coalesce(p.content->>'class_name',''))) = v_learner_class
    );

  RETURN v_items;
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_parent_publications(uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_parent_publications(uuid, text, text) TO anon, authenticated;

COMMIT;
