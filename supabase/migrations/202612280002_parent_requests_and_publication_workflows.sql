-- JengaEdu: parent document request inbox and safe school-side review.
-- Additive migration: does not alter existing learner, fee, report or certificate records.
BEGIN;

CREATE TABLE IF NOT EXISTS public.parent_portal_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id uuid NOT NULL REFERENCES public.schools(id) ON DELETE CASCADE,
  learner_id text NOT NULL,
  learner_name text NOT NULL,
  admission_number text NOT NULL,
  class_name text NOT NULL DEFAULT '',
  request_type text NOT NULL CHECK (request_type IN ('leaving_certificate','fee_statement')),
  message text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','completed','declined')),
  review_note text,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS parent_portal_requests_school_status_idx
  ON public.parent_portal_requests(school_id,status,created_at DESC);
CREATE INDEX IF NOT EXISTS parent_portal_requests_learner_idx
  ON public.parent_portal_requests(school_id,learner_id,created_at DESC);

ALTER TABLE public.parent_portal_requests ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS jenga_parent_requests_staff_select ON public.parent_portal_requests;
DROP POLICY IF EXISTS jenga_parent_requests_staff_update ON public.parent_portal_requests;
CREATE POLICY jenga_parent_requests_staff_select
  ON public.parent_portal_requests FOR SELECT TO authenticated
  USING (public.jengaedu_parent_member_check(school_id::text));
CREATE POLICY jenga_parent_requests_staff_update
  ON public.parent_portal_requests FOR UPDATE TO authenticated
  USING (public.jengaedu_parent_member_check(school_id::text))
  WITH CHECK (public.jengaedu_parent_member_check(school_id::text));
GRANT SELECT, UPDATE ON public.parent_portal_requests TO authenticated;
REVOKE ALL ON public.parent_portal_requests FROM anon;

CREATE OR REPLACE FUNCTION public.create_parent_portal_request(
  p_school_id uuid,
  p_learner_id text,
  p_request_type text,
  p_message text DEFAULT ''
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,auth,pg_temp AS $$
DECLARE
  v_learner jsonb;
  v_id uuid;
BEGIN
  IF p_request_type NOT IN ('leaving_certificate','fee_statement') THEN
    RAISE EXCEPTION 'Unsupported parent request type';
  END IF;
  SELECT l.item INTO v_learner
  FROM public.school_state_shared ss
  JOIN public.schools sc ON sc.id::text=ss.id AND sc.status='active'
  CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(ss.data->'learners')='array' THEN ss.data->'learners' ELSE '[]'::jsonb END
  ) l(item)
  WHERE sc.id=p_school_id
    AND l.item->>'id'=p_learner_id
    AND coalesce(l.item->>'status','') NOT IN ('Archived','Deleted','Alumni')
  LIMIT 1;
  IF v_learner IS NULL THEN RAISE EXCEPTION 'Learner could not be verified for this school'; END IF;
  INSERT INTO public.parent_portal_requests(
    school_id,learner_id,learner_name,admission_number,class_name,request_type,message
  ) VALUES (
    p_school_id,p_learner_id,coalesce(v_learner->>'name',''),coalesce(v_learner->>'adm',''),
    coalesce(v_learner->>'class',''),p_request_type,left(coalesce(p_message,''),1000)
  ) RETURNING id INTO v_id;
  RETURN jsonb_build_object('ok',true,'request_id',v_id,'status','pending');
END;
$$;
REVOKE ALL ON FUNCTION public.create_parent_portal_request(uuid,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_parent_portal_request(uuid,text,text,text) TO anon,authenticated;

COMMIT;
