-- JengaEdu Teaching Resources Portal: paid schemes and lesson plans.
-- Payment references are never auto-approved by the client. A trusted school
-- administrator verifies M-Pesa outside the browser and updates status to verified.
BEGIN;
CREATE TABLE IF NOT EXISTS public.teaching_resource_orders (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 school_id uuid NOT NULL REFERENCES public.schools(id) ON DELETE CASCADE,
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 resource_type text NOT NULL CHECK (resource_type IN ('scheme','lesson')),
 amount_kes integer NOT NULL CHECK (
   (resource_type='scheme' AND amount_kes=20) OR
   (resource_type='lesson' AND amount_kes=10)
 ),
 mpesa_reference text NOT NULL,
 status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','verified','rejected')),
 created_at timestamptz NOT NULL DEFAULT now(),
 verified_at timestamptz,
 used_at timestamptz,
 admin_note text
);
CREATE INDEX IF NOT EXISTS teaching_resource_orders_owner_idx
 ON public.teaching_resource_orders(school_id,user_id,status,created_at DESC);
ALTER TABLE public.teaching_resource_orders ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS jtr_orders_select_own ON public.teaching_resource_orders;
DROP POLICY IF EXISTS jtr_orders_insert_own ON public.teaching_resource_orders;
DROP POLICY IF EXISTS jtr_orders_update_own_used ON public.teaching_resource_orders;
CREATE POLICY jtr_orders_select_own ON public.teaching_resource_orders
 FOR SELECT TO authenticated USING (
   user_id=auth.uid() AND public.jengaedu_parent_member_check(school_id::text)
 );
CREATE POLICY jtr_orders_insert_own ON public.teaching_resource_orders
 FOR INSERT TO authenticated WITH CHECK (
   user_id=auth.uid() AND status='pending' AND used_at IS NULL
   AND public.jengaedu_parent_member_check(school_id::text)
 );
CREATE POLICY jtr_orders_update_own_used ON public.teaching_resource_orders
 FOR UPDATE TO authenticated USING (
   user_id=auth.uid() AND status='verified' AND used_at IS NULL
   AND public.jengaedu_parent_member_check(school_id::text)
 ) WITH CHECK (
   user_id=auth.uid() AND status='verified'
   AND public.jengaedu_parent_member_check(school_id::text)
 );
GRANT SELECT,INSERT,UPDATE ON public.teaching_resource_orders TO authenticated;

CREATE TABLE IF NOT EXISTS public.teaching_resource_documents (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 school_id uuid NOT NULL REFERENCES public.schools(id) ON DELETE CASCADE,
 created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 document_type text NOT NULL CHECK(document_type IN ('scheme','lesson')),
 title text NOT NULL,
 grade text NOT NULL,
 learning_area text NOT NULL,
 term text NOT NULL,
 year text NOT NULL,
 content jsonb NOT NULL DEFAULT '{}'::jsonb,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS teaching_resource_documents_owner_idx
 ON public.teaching_resource_documents(school_id,created_by,created_at DESC);
ALTER TABLE public.teaching_resource_documents ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS jtr_documents_select_own ON public.teaching_resource_documents;
DROP POLICY IF EXISTS jtr_documents_insert_own ON public.teaching_resource_documents;
CREATE POLICY jtr_documents_select_own ON public.teaching_resource_documents
 FOR SELECT TO authenticated USING (
   created_by=auth.uid() AND public.jengaedu_parent_member_check(school_id::text)
 );
CREATE POLICY jtr_documents_insert_own ON public.teaching_resource_documents
 FOR INSERT TO authenticated WITH CHECK (
   created_by=auth.uid() AND public.jengaedu_parent_member_check(school_id::text)
 );
GRANT SELECT,INSERT ON public.teaching_resource_documents TO authenticated;
COMMIT;

-- ADMIN VERIFICATION (run only after independently confirming the M-Pesa receipt):
-- UPDATE public.teaching_resource_orders
-- SET status='verified', verified_at=now(), admin_note='M-Pesa confirmed'
-- WHERE school_id='<SCHOOL-UUID>' AND mpesa_reference='<CONFIRMED-CODE>'
--   AND status='pending';
