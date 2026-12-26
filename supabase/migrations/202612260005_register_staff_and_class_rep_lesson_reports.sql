-- JengaEdu: register-selected staff clocking + class representative daily lesson accountability.
-- Run after 202612260004_staff_daily_checkin_checkout.sql and the 202612190001 parent portal migration.
BEGIN;

-- Staff attendance is attributed to the selected staff-register record; user_id remains
-- the authenticated operator who submitted the event for audit/security purposes.
ALTER TABLE public.school_staff_attendance
  ADD COLUMN IF NOT EXISTS staff_id text,
  ADD COLUMN IF NOT EXISTS staff_name text,
  ADD COLUMN IF NOT EXISTS actor_user_id uuid;
UPDATE public.school_staff_attendance SET actor_user_id=user_id WHERE actor_user_id IS NULL;
ALTER TABLE public.school_staff_attendance ALTER COLUMN staff_id DROP NOT NULL;
ALTER TABLE public.school_staff_attendance DROP CONSTRAINT IF EXISTS school_staff_attendance_one_per_day;
ALTER TABLE public.school_staff_attendance DROP CONSTRAINT IF EXISTS school_staff_attendance_school_id_user_id_work_date_key;
CREATE UNIQUE INDEX IF NOT EXISTS school_staff_attendance_staff_day_uq
  ON public.school_staff_attendance(school_id,staff_id,work_date) WHERE staff_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS school_staff_attendance_staff_day_idx
  ON public.school_staff_attendance(school_id,work_date,staff_id);

DROP POLICY IF EXISTS "staff view own attendance and admins view school attendance" ON public.school_staff_attendance;
CREATE POLICY "staff view own attendance and admins view school attendance" ON public.school_staff_attendance
FOR SELECT TO authenticated USING (
  user_id=auth.uid() OR EXISTS(SELECT 1 FROM public.school_memberships m WHERE m.school_id=school_staff_attendance.school_id AND m.user_id=auth.uid() AND m.status='active' AND m.role IN ('school_admin','headteacher','deputy_headteacher')) OR public.is_platform_admin()
);

CREATE OR REPLACE FUNCTION public.jenga_staff_selected_attendance(p_school_id uuid,p_staff_id text,p_work_date date)
RETURNS SETOF public.school_staff_attendance LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.school_memberships m JOIN public.schools s ON s.id=m.school_id WHERE m.school_id=p_school_id AND m.user_id=auth.uid() AND m.status='active' AND s.status='active') THEN RAISE EXCEPTION 'No active school membership'; END IF;
 RETURN QUERY SELECT a.* FROM public.school_staff_attendance a WHERE a.school_id=p_school_id AND a.staff_id=p_staff_id AND a.work_date=p_work_date;
END $$;
REVOKE ALL ON FUNCTION public.jenga_staff_selected_attendance(uuid,text,date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.jenga_staff_selected_attendance(uuid,text,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.jenga_staff_check_in_by_register(
  p_school_id uuid,p_staff_id text,p_staff_name text,p_event_at timestamptz,p_offline boolean DEFAULT false
) RETURNS public.school_staff_attendance
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE v_actor uuid:=auth.uid(); v_date date; v_row public.school_staff_attendance; v_state jsonb;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'Sign in to the school workspace first'; END IF;
  IF nullif(trim(p_staff_id),'') IS NULL OR nullif(trim(p_staff_name),'') IS NULL THEN RAISE EXCEPTION 'Select a staff member from the register'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.school_memberships m JOIN public.schools s ON s.id=m.school_id WHERE m.school_id=p_school_id AND m.user_id=v_actor AND lower(m.status::text)='active' AND lower(s.status::text)='active') THEN RAISE EXCEPTION 'You do not have active access to this school'; END IF;
  SELECT data INTO v_state FROM public.school_state_shared WHERE id=p_school_id::text;
  IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v_state->'teachers')='array' THEN v_state->'teachers' ELSE '[]'::jsonb END) t(item) WHERE t.item->>'id'=p_staff_id AND lower(trim(coalesce(t.item->>'name','')))=lower(trim(p_staff_name))) THEN RAISE EXCEPTION 'Selected name does not match an active teacher-register record'; END IF;
  IF p_event_at IS NULL OR p_event_at>now()+interval '10 minutes' THEN RAISE EXCEPTION 'Invalid check-in time'; END IF;
  v_date:=(p_event_at AT TIME ZONE 'Africa/Nairobi')::date;
  INSERT INTO public.school_staff_attendance(school_id,user_id,actor_user_id,staff_id,staff_name,work_date,checked_in_at,checked_in_server_at,checked_in_offline)
  VALUES(p_school_id,v_actor,v_actor,p_staff_id,trim(p_staff_name),v_date,p_event_at,now(),coalesce(p_offline,false))
  ON CONFLICT (school_id,staff_id,work_date) WHERE staff_id IS NOT NULL DO NOTHING RETURNING * INTO v_row;
  IF v_row.id IS NULL THEN RAISE EXCEPTION 'This staff member has already checked in for this school day'; END IF;
  RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.jenga_staff_check_out_by_register(
  p_school_id uuid,p_staff_id text,p_staff_name text,p_event_at timestamptz,p_offline boolean DEFAULT false
) RETURNS public.school_staff_attendance
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE v_actor uuid:=auth.uid(); v_date date; v_row public.school_staff_attendance; v_state jsonb;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'Sign in to the school workspace first'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.school_memberships m JOIN public.schools s ON s.id=m.school_id WHERE m.school_id=p_school_id AND m.user_id=v_actor AND lower(m.status::text)='active' AND lower(s.status::text)='active') THEN RAISE EXCEPTION 'You do not have active access to this school'; END IF;
  SELECT data INTO v_state FROM public.school_state_shared WHERE id=p_school_id::text;
  IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v_state->'teachers')='array' THEN v_state->'teachers' ELSE '[]'::jsonb END) t(item) WHERE t.item->>'id'=p_staff_id AND lower(trim(coalesce(t.item->>'name','')))=lower(trim(p_staff_name))) THEN RAISE EXCEPTION 'Selected name does not match an active teacher-register record'; END IF;
  IF p_event_at IS NULL OR p_event_at>now()+interval '10 minutes' THEN RAISE EXCEPTION 'Invalid check-out time'; END IF;
  v_date:=(p_event_at AT TIME ZONE 'Africa/Nairobi')::date;
  UPDATE public.school_staff_attendance SET checked_out_at=p_event_at,checked_out_server_at=now(),checked_out_offline=coalesce(p_offline,false),updated_at=now(),actor_user_id=v_actor
  WHERE school_id=p_school_id AND staff_id=p_staff_id AND work_date=v_date AND checked_in_at IS NOT NULL AND checked_out_at IS NULL
  RETURNING * INTO v_row;
  IF v_row.id IS NULL THEN RAISE EXCEPTION 'No open check-in found for this staff member today, or they have already checked out'; END IF;
  RETURN v_row;
END $$;
REVOKE ALL ON FUNCTION public.jenga_staff_check_in_by_register(uuid,text,text,timestamptz,boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.jenga_staff_check_out_by_register(uuid,text,text,timestamptz,boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.jenga_staff_check_in_by_register(uuid,text,text,timestamptz,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.jenga_staff_check_out_by_register(uuid,text,text,timestamptz,boolean) TO authenticated;

-- Public parent-results verification is reused to check whether the verified learner
-- has been designated by the school as a class representative.
CREATE OR REPLACE FUNCTION public.get_public_class_rep_status(p_school_id uuid,p_admission text,p_name text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE v_state jsonb; v_learner jsonb;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.schools s WHERE s.id=p_school_id AND lower(s.status::text)='active') THEN RETURN jsonb_build_object('ok',false,'class_representative',false); END IF;
 SELECT data INTO v_state FROM public.school_state_shared WHERE id=p_school_id::text;
 IF v_state IS NULL THEN RETURN jsonb_build_object('ok',false,'class_representative',false); END IF;
 SELECT item INTO v_learner FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v_state->'learners')='array' THEN v_state->'learners' ELSE '[]'::jsonb END) x(item)
 WHERE lower(trim(coalesce(item->>'adm','')))=lower(trim(p_admission))
 AND lower(regexp_replace(trim(coalesce(item->>'name','')),'\s+',' ','g'))=lower(regexp_replace(trim(p_name),'\s+',' ','g'))
 AND coalesce(item->>'status','Active') NOT IN ('Archived','Deleted','Alumni') LIMIT 1;
 RETURN jsonb_build_object('ok',v_learner IS NOT NULL,'class_representative',coalesce(lower(v_learner->>'classRepresentative')='true',false));
END $$;
REVOKE ALL ON FUNCTION public.get_public_class_rep_status(uuid,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_class_rep_status(uuid,text,text) TO anon,authenticated;

-- Daily class representative submissions. Only an appointed representative in the
-- school's shared learner register can submit; the public endpoint cannot read reports.
CREATE TABLE IF NOT EXISTS public.school_class_rep_lesson_reports(
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id uuid NOT NULL REFERENCES public.schools(id) ON DELETE CASCADE,
  learner_admission text NOT NULL,
  learner_name text NOT NULL,
  class_name text NOT NULL,
  report_date date NOT NULL,
  lessons jsonb NOT NULL CHECK(jsonb_typeof(lessons)='array'),
  submitted_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(school_id,learner_admission,report_date)
);
ALTER TABLE public.school_class_rep_lesson_reports ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS school_class_rep_reports_admin_read ON public.school_class_rep_lesson_reports;
CREATE POLICY school_class_rep_reports_admin_read ON public.school_class_rep_lesson_reports
FOR SELECT TO authenticated USING (
  EXISTS(SELECT 1 FROM public.school_memberships m WHERE m.school_id=school_class_rep_lesson_reports.school_id AND m.user_id=auth.uid() AND m.status='active' AND m.role IN ('school_admin','headteacher','deputy_headteacher'))
  OR public.is_platform_admin()
);
REVOKE INSERT,UPDATE,DELETE ON public.school_class_rep_lesson_reports FROM anon,authenticated;
GRANT SELECT ON public.school_class_rep_lesson_reports TO authenticated;

CREATE OR REPLACE FUNCTION public.submit_class_rep_daily_lesson_report(
 p_school_id uuid,p_admission text,p_name text,p_report_date date,p_lessons jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE v_state jsonb; v_learner jsonb; v_today date; v_id uuid;
BEGIN
 IF p_school_id IS NULL OR p_report_date IS NULL OR p_lessons IS NULL OR jsonb_typeof(p_lessons)<>'array' OR jsonb_array_length(p_lessons)<1 OR jsonb_array_length(p_lessons)>15 THEN RAISE EXCEPTION 'Provide a date and between 1 and 15 lesson entries'; END IF;
 v_today:=(now() AT TIME ZONE 'Africa/Nairobi')::date;
 IF p_report_date<>v_today THEN RAISE EXCEPTION 'Class representatives can submit reports for today only'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.schools s WHERE s.id=p_school_id AND lower(s.status::text)='active') THEN RAISE EXCEPTION 'School is not available'; END IF;
 SELECT data INTO v_state FROM public.school_state_shared WHERE id=p_school_id::text;
 IF v_state IS NULL THEN RAISE EXCEPTION 'School learner register is unavailable'; END IF;
 SELECT item INTO v_learner FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v_state->'learners')='array' THEN v_state->'learners' ELSE '[]'::jsonb END) x(item)
 WHERE lower(trim(coalesce(item->>'adm','')))=lower(trim(p_admission))
 AND lower(regexp_replace(trim(coalesce(item->>'name','')),'\s+',' ','g'))=lower(regexp_replace(trim(p_name),'\s+',' ','g'))
 AND coalesce(item->>'status','Active') NOT IN ('Archived','Deleted','Alumni') LIMIT 1;
 IF v_learner IS NULL OR lower(coalesce(v_learner->>'classRepresentative','false'))<>'true' THEN RAISE EXCEPTION 'This learner is not the appointed class representative. Contact the school office'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_lessons) x(item) WHERE nullif(trim(item->>'subject'),'') IS NULL OR nullif(trim(item->>'teacher'),'') IS NULL OR item->>'status' NOT IN ('taught','missed') OR coalesce(item->>'present','') !~ '^\d+$' OR coalesce(item->>'total','') !~ '^[1-9]\d*$' OR (item->>'present')::int>(item->>'total')::int) THEN RAISE EXCEPTION 'One or more lesson entries are incomplete or invalid'; END IF;
 INSERT INTO public.school_class_rep_lesson_reports(school_id,learner_admission,learner_name,class_name,report_date,lessons)
 VALUES(p_school_id,v_learner->>'adm',v_learner->>'name',coalesce(v_learner->>'class',''),p_report_date,p_lessons)
 ON CONFLICT(school_id,learner_admission,report_date) DO UPDATE SET lessons=excluded.lessons,submitted_at=now()
 RETURNING id INTO v_id;
 RETURN jsonb_build_object('ok',true,'report_id',v_id,'message','Daily lesson report saved');
END $$;
REVOKE ALL ON FUNCTION public.submit_class_rep_daily_lesson_report(uuid,text,text,date,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_class_rep_daily_lesson_report(uuid,text,text,date,jsonb) TO anon,authenticated;
COMMIT;
