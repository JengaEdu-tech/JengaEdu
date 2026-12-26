-- JengaEdu staff attendance PIN security.
-- Apply after 202612260005_register_staff_and_class_rep_lesson_reports.sql.
BEGIN;
DO $$
BEGIN
  IF to_regclass('public.school_staff_attendance') IS NULL THEN
    RAISE EXCEPTION 'Missing prerequisite: run migration 202612260004_staff_daily_checkin_checkout.sql first';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='school_staff_attendance' AND column_name='staff_id')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='school_staff_attendance' AND column_name='actor_user_id') THEN
    RAISE EXCEPTION 'Missing prerequisite: run migration 202612260005_register_staff_and_class_rep_lesson_reports.sql before the PIN security migration';
  END IF;
END $$;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE TABLE IF NOT EXISTS public.school_staff_attendance_pins (
  school_id uuid NOT NULL REFERENCES public.schools(id) ON DELETE CASCADE,
  staff_id text NOT NULL,
  staff_name text NOT NULL,
  pin_hash text NOT NULL,
  failed_attempts integer NOT NULL DEFAULT 0 CHECK (failed_attempts >= 0),
  locked_until timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (school_id, staff_id)
);
ALTER TABLE public.school_staff_attendance_pins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.school_staff_attendance_pins FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.jenga_staff_set_attendance_pin(
 p_school_id uuid, p_staff_id text, p_staff_name text, p_pin text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,extensions,pg_temp AS $$
DECLARE v_state jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.school_memberships m JOIN public.schools s ON s.id=m.school_id
   WHERE m.school_id=p_school_id AND m.user_id=auth.uid() AND m.status='active' AND s.status='active'
   AND m.role IN ('school_admin','headteacher','deputy_headteacher')) AND NOT public.is_platform_admin()
 THEN RAISE EXCEPTION 'Only a school administrator, headteacher or deputy can set staff PINs'; END IF;
 IF p_pin !~ '^\d{6}$' THEN RAISE EXCEPTION 'PIN must contain exactly 6 digits'; END IF;
 SELECT data INTO v_state FROM public.school_state_shared WHERE id=p_school_id::text;
 IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v_state->'teachers')='array' THEN v_state->'teachers' ELSE '[]'::jsonb END) t(item)
   WHERE t.item->>'id'=p_staff_id AND lower(trim(coalesce(t.item->>'name','')))=lower(trim(p_staff_name)))
 THEN RAISE EXCEPTION 'Teacher does not match the school staff register'; END IF;
 INSERT INTO public.school_staff_attendance_pins(school_id,staff_id,staff_name,pin_hash,failed_attempts,locked_until,updated_at)
 VALUES(p_school_id,p_staff_id,trim(p_staff_name),extensions.crypt(p_pin,extensions.gen_salt('bf',10)),0,NULL,now())
 ON CONFLICT(school_id,staff_id) DO UPDATE SET staff_name=excluded.staff_name,pin_hash=excluded.pin_hash,failed_attempts=0,locked_until=NULL,updated_at=now();
 RETURN jsonb_build_object('ok',true,'message','Attendance PIN set');
END $$;
REVOKE ALL ON FUNCTION public.jenga_staff_set_attendance_pin(uuid,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.jenga_staff_set_attendance_pin(uuid,text,text,text) TO authenticated;

-- Remove access to earlier name-only RPCs when they exist.
-- These functions are created by migration 202612260005, but installations
-- that applied only the PIN migration may not have them; a direct REVOKE
-- would raise 42883 (undefined_function) and abort this entire migration.
DO $$
BEGIN
  IF to_regprocedure('public.jenga_staff_check_in_by_register(uuid,text,text,timestamp with time zone,boolean)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.jenga_staff_check_in_by_register(uuid,text,text,timestamptz,boolean) FROM PUBLIC, anon, authenticated';
  END IF;
  IF to_regprocedure('public.jenga_staff_check_out_by_register(uuid,text,text,timestamp with time zone,boolean)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.jenga_staff_check_out_by_register(uuid,text,text,timestamptz,boolean) FROM PUBLIC, anon, authenticated';
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.jenga_staff_check_in_by_register_pin(
 p_school_id uuid,p_staff_id text,p_staff_name text,p_event_at timestamptz,p_offline boolean DEFAULT false,p_pin text DEFAULT NULL
) RETURNS public.school_staff_attendance LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,extensions,pg_temp AS $$
DECLARE v_pin public.school_staff_attendance_pins%ROWTYPE; v_row public.school_staff_attendance; v_actor uuid:=auth.uid(); v_date date;
BEGIN
 IF v_actor IS NULL THEN RAISE EXCEPTION 'Sign in to the school workspace first'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.school_memberships m JOIN public.schools s ON s.id=m.school_id WHERE m.school_id=p_school_id AND m.user_id=v_actor AND m.status='active' AND s.status='active') THEN RAISE EXCEPTION 'No active access to this school'; END IF;
 SELECT * INTO v_pin FROM public.school_staff_attendance_pins WHERE school_id=p_school_id AND staff_id=p_staff_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'No attendance PIN is set for this teacher. Ask the school administrator'; END IF;
 IF v_pin.locked_until IS NOT NULL AND v_pin.locked_until>now() THEN RAISE EXCEPTION 'PIN temporarily locked after repeated failures. Contact the school office'; END IF;
 IF p_pin IS NULL OR p_pin !~ '^\d{6}$' OR extensions.crypt(p_pin,v_pin.pin_hash)<>v_pin.pin_hash THEN
   UPDATE public.school_staff_attendance_pins SET failed_attempts=failed_attempts+1,locked_until=CASE WHEN failed_attempts+1>=5 THEN now()+interval '15 minutes' ELSE locked_until END,updated_at=now() WHERE school_id=p_school_id AND staff_id=p_staff_id;
   RAISE EXCEPTION 'Incorrect PIN';
 END IF;
 UPDATE public.school_staff_attendance_pins SET failed_attempts=0,locked_until=NULL,updated_at=now() WHERE school_id=p_school_id AND staff_id=p_staff_id;
 IF lower(trim(v_pin.staff_name))<>lower(trim(p_staff_name)) THEN RAISE EXCEPTION 'Selected name does not match the PIN record'; END IF;
 IF p_event_at IS NULL OR p_event_at>now()+interval '10 minutes' THEN RAISE EXCEPTION 'Invalid check-in time'; END IF;
 v_date:=(p_event_at AT TIME ZONE 'Africa/Nairobi')::date;
 INSERT INTO public.school_staff_attendance(school_id,user_id,actor_user_id,staff_id,staff_name,work_date,checked_in_at,checked_in_server_at,checked_in_offline)
 VALUES(p_school_id,v_actor,v_actor,p_staff_id,trim(p_staff_name),v_date,p_event_at,now(),coalesce(p_offline,false))
 ON CONFLICT(school_id,staff_id,work_date) WHERE staff_id IS NOT NULL DO NOTHING RETURNING * INTO v_row;
 IF v_row.id IS NULL THEN RAISE EXCEPTION 'This staff member has already checked in today'; END IF;
 RETURN v_row;
END $$;

CREATE OR REPLACE FUNCTION public.jenga_staff_check_out_by_register_pin(
 p_school_id uuid,p_staff_id text,p_staff_name text,p_event_at timestamptz,p_offline boolean DEFAULT false,p_pin text DEFAULT NULL
) RETURNS public.school_staff_attendance LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,extensions,pg_temp AS $$
DECLARE v_pin public.school_staff_attendance_pins%ROWTYPE; v_row public.school_staff_attendance; v_actor uuid:=auth.uid(); v_date date;
BEGIN
 IF v_actor IS NULL THEN RAISE EXCEPTION 'Sign in to the school workspace first'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.school_memberships m JOIN public.schools s ON s.id=m.school_id WHERE m.school_id=p_school_id AND m.user_id=v_actor AND m.status='active' AND s.status='active') THEN RAISE EXCEPTION 'No active access to this school'; END IF;
 SELECT * INTO v_pin FROM public.school_staff_attendance_pins WHERE school_id=p_school_id AND staff_id=p_staff_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'No attendance PIN is set for this teacher. Ask the school administrator'; END IF;
 IF v_pin.locked_until IS NOT NULL AND v_pin.locked_until>now() THEN RAISE EXCEPTION 'PIN temporarily locked after repeated failures. Contact the school office'; END IF;
 IF p_pin IS NULL OR p_pin !~ '^\d{6}$' OR extensions.crypt(p_pin,v_pin.pin_hash)<>v_pin.pin_hash THEN
   UPDATE public.school_staff_attendance_pins SET failed_attempts=failed_attempts+1,locked_until=CASE WHEN failed_attempts+1>=5 THEN now()+interval '15 minutes' ELSE locked_until END,updated_at=now() WHERE school_id=p_school_id AND staff_id=p_staff_id;
   RAISE EXCEPTION 'Incorrect PIN';
 END IF;
 UPDATE public.school_staff_attendance_pins SET failed_attempts=0,locked_until=NULL,updated_at=now() WHERE school_id=p_school_id AND staff_id=p_staff_id;
 IF lower(trim(v_pin.staff_name))<>lower(trim(p_staff_name)) THEN RAISE EXCEPTION 'Selected name does not match the PIN record'; END IF;
 IF p_event_at IS NULL OR p_event_at>now()+interval '10 minutes' THEN RAISE EXCEPTION 'Invalid check-out time'; END IF;
 v_date:=(p_event_at AT TIME ZONE 'Africa/Nairobi')::date;
 UPDATE public.school_staff_attendance SET checked_out_at=p_event_at,checked_out_server_at=now(),checked_out_offline=coalesce(p_offline,false),updated_at=now(),actor_user_id=v_actor
 WHERE school_id=p_school_id AND staff_id=p_staff_id AND work_date=v_date AND checked_in_at IS NOT NULL AND checked_out_at IS NULL RETURNING * INTO v_row;
 IF v_row.id IS NULL THEN RAISE EXCEPTION 'No open check-in found for this staff member today, or already checked out'; END IF;
 RETURN v_row;
END $$;
REVOKE ALL ON FUNCTION public.jenga_staff_check_in_by_register_pin(uuid,text,text,timestamptz,boolean,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.jenga_staff_check_out_by_register_pin(uuid,text,text,timestamptz,boolean,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.jenga_staff_check_in_by_register_pin(uuid,text,text,timestamptz,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.jenga_staff_check_out_by_register_pin(uuid,text,text,timestamptz,boolean,text) TO authenticated;
COMMIT;
