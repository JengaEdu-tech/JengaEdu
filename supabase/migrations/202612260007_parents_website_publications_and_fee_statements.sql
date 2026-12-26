-- JengaEdu: Parents Website publications (fees, statements and school information)
-- Safe to apply to an existing project. Does not replace school or learner data.
BEGIN;

CREATE TABLE IF NOT EXISTS public.parent_portal_publications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id uuid NOT NULL REFERENCES public.schools(id) ON DELETE CASCADE,
  learner_id text NULL,
  publication_type text NOT NULL,
  title text NOT NULL,
  summary text NOT NULL DEFAULT '',
  document_html text NULL,
  content jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_published boolean NOT NULL DEFAULT false,
  published_at timestamptz NULL,
  unpublished_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  created_by uuid NULL REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_by uuid NULL REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS parent_portal_publications_school_created_idx
  ON public.parent_portal_publications (school_id, created_at DESC);
CREATE INDEX IF NOT EXISTS parent_portal_publications_school_learner_type_idx
  ON public.parent_portal_publications (school_id, learner_id, publication_type);
CREATE INDEX IF NOT EXISTS parent_portal_publications_public_lookup_idx
  ON public.parent_portal_publications (school_id, is_published, published_at DESC);

ALTER TABLE public.parent_portal_publications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS jenga_parent_publications_staff_select ON public.parent_portal_publications;
DROP POLICY IF EXISTS jenga_parent_publications_staff_insert ON public.parent_portal_publications;
DROP POLICY IF EXISTS jenga_parent_publications_staff_update ON public.parent_portal_publications;

CREATE POLICY jenga_parent_publications_staff_select
ON public.parent_portal_publications FOR SELECT TO authenticated
USING (public.jengaedu_parent_member_check(school_id::text));

CREATE POLICY jenga_parent_publications_staff_insert
ON public.parent_portal_publications FOR INSERT TO authenticated
WITH CHECK (public.jengaedu_parent_member_check(school_id::text));

CREATE POLICY jenga_parent_publications_staff_update
ON public.parent_portal_publications FOR UPDATE TO authenticated
USING (public.jengaedu_parent_member_check(school_id::text))
WITH CHECK (public.jengaedu_parent_member_check(school_id::text));

GRANT SELECT, INSERT, UPDATE ON public.parent_portal_publications TO authenticated;
REVOKE ALL ON public.parent_portal_publications FROM anon;

-- Public access is deliberately through this verified lookup only.
-- It repeats the learner identity check and never exposes unpublished items.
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
  v_items jsonb;
BEGIN
  SELECT st.data
    INTO v_state
  FROM public.school_state_shared st
  WHERE st.id = p_school_id::text;

  IF v_state IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT l.item
    INTO v_learner
  FROM jsonb_array_elements(
    CASE WHEN jsonb_typeof(v_state->'learners') = 'array'
         THEN v_state->'learners' ELSE '[]'::jsonb END
  ) AS l(item)
  WHERE lower(btrim(coalesce(l.item->>'adm',''))) = lower(btrim(coalesce(p_admission,'')))
    AND lower(regexp_replace(btrim(coalesce(l.item->>'name','')), '\s+', ' ', 'g'))
        = lower(regexp_replace(btrim(coalesce(p_name,'')), '\s+', ' ', 'g'))
    AND coalesce(l.item->>'status','') NOT IN ('Archived','Deleted','Alumni')
  LIMIT 1;

  IF v_learner IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;

  v_learner_id := v_learner->>'id';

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
      )
      ORDER BY p.published_at DESC NULLS LAST, p.created_at DESC
    ),
    '[]'::jsonb
  )
  INTO v_items
  FROM public.parent_portal_publications p
  WHERE p.school_id = p_school_id
    AND p.is_published = true
    AND (p.learner_id IS NULL OR p.learner_id = v_learner_id);

  RETURN v_items;
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_parent_publications(uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_parent_publications(uuid, text, text) TO anon, authenticated;

COMMIT;
