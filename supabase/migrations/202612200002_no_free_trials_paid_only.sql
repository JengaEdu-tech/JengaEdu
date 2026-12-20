-- JengaEdu paid-only access: NO free trials and NO grace-period access.
-- KSh 4,000 per school per academic term (three months), manual M-Pesa only.
-- Additive and data-preserving: retains schools, learners, staff, invoices and verified payments.
-- Apply AFTER 202612200001_manual_termly_subscription_owner_portal.sql.

begin;

-- FIX: Ensure the manual payment and activation-code tables exist BEFORE compiling
-- redeem_subscription_activation_code(). This is safe to rerun and preserves existing rows.
-- Run after the core JengaEdu subscription migrations (202611150001 and 202611200003).

create table if not exists public.manual_subscription_payments (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  invoice_id uuid not null references public.subscription_invoices(id) on delete restrict,
  mpesa_code text not null,
  payer_phone text,
  amount numeric(12,2) not null default 4000 check (amount = 4000),
  payment_channel text not null default 'Lipa na M-Pesa / Pochi la Biashara',
  status text not null default 'pending' check (status in ('pending','verified','rejected')),
  submitted_by uuid not null references auth.users(id),
  submitted_at timestamptz not null default now(),
  verified_by uuid references auth.users(id),
  verified_at timestamptz,
  rejection_reason text,
  constraint manual_subscription_payments_mpesa_code_key unique (mpesa_code)
);

create table if not exists public.subscription_activation_codes (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  invoice_id uuid not null references public.subscription_invoices(id) on delete restrict,
  payment_id uuid not null unique references public.manual_subscription_payments(id) on delete restrict,
  code_hash text not null unique,
  expires_at timestamptz not null default now() + interval '30 days',
  redeemed_at timestamptz,
  redeemed_by uuid references auth.users(id),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists manual_subscription_payments_school_idx
  on public.manual_subscription_payments(school_id, submitted_at desc);
create index if not exists manual_subscription_payments_status_idx
  on public.manual_subscription_payments(status, submitted_at desc);

alter table public.manual_subscription_payments enable row level security;
alter table public.subscription_activation_codes enable row level security;


-- Disable trials in the plan and move all unearned trial/past-due access to payment required.
update public.subscription_plans
set monthly_amount=4000, trial_days=0, name='JengaEdu School Termly', is_active=true
where id='school-monthly';

update public.school_subscriptions
set status='pending_approval', trial_started_at=null, trial_ends_at=null,
    grace_ends_at=null, updated_at=now()
where status in ('trialing','past_due');

-- New school registrations and later school approvals never start a trial.
create or replace function public.ensure_school_subscription()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare v_plan public.subscription_plans%rowtype;
begin
  select * into v_plan from public.subscription_plans where id='school-monthly' and is_active;
  if not found then raise exception 'JengaEdu termly subscription plan is not configured'; end if;
  if tg_op='INSERT' then
    insert into public.school_subscriptions(school_id,plan_id,status)
    values(new.id,v_plan.id,'pending_approval') on conflict(school_id) do nothing;
  elsif new.status in ('suspended','rejected') then
    update public.school_subscriptions
       set status='suspended', suspended_at=coalesce(suspended_at,now()), updated_at=now()
     where school_id=new.id and status not in ('cancelled','suspended');
  elsif old.status is distinct from new.status and new.status='active' then
    -- Approval of a school is not subscription activation.
    insert into public.school_subscriptions(school_id,plan_id,status)
    values(new.id,v_plan.id,'pending_approval') on conflict(school_id) do nothing;
  end if;
  return new;
end $$;

-- Allow an unpaid/pending school to create an invoice so it can pay before activation.
create or replace function public.create_subscription_invoice(p_school_id uuid)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare
 v_sub public.school_subscriptions%rowtype;
 v_plan public.subscription_plans%rowtype;
 v_start timestamptz;
 v_end timestamptz;
 v_invoice uuid;
 v_number text;
begin
 if auth.uid() is null or not exists(
   select 1 from public.school_memberships m
   where m.school_id=p_school_id and m.user_id=auth.uid()
     and m.status='active' and m.role in ('school_admin','bursar')
 ) then raise exception 'School administrator or bursar access required'; end if;
 select * into v_sub from public.school_subscriptions where school_id=p_school_id for update;
 if not found or v_sub.status in ('cancelled','suspended') then
   raise exception 'Subscription is not available for payment';
 end if;
 select * into v_plan from public.subscription_plans where id=v_sub.plan_id and is_active;
 if not found then raise exception 'Subscription plan unavailable'; end if;
 select id into v_invoice from public.subscription_invoices
  where school_id=p_school_id and status in ('unpaid','pending')
  order by created_at desc limit 1;
 if v_invoice is not null then return v_invoice; end if;
 v_start:=greatest(coalesce(v_sub.current_period_end,'-infinity'::timestamptz),now());
 v_end:=v_start+interval '3 months';
 v_number:='JEG-'||to_char(now(),'YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 insert into public.subscription_invoices(
   school_id,subscription_id,invoice_number,description,amount_due,period_start,period_end,status
 ) values(
   p_school_id,v_sub.id,v_number,'JengaEdu school subscription — academic term',
   4000,v_start,v_end,'unpaid'
 ) returning id into v_invoice;
 return v_invoice;
end $$;

-- A redeemed code activates exactly the paid three-month invoice; no grace days are added.
create or replace function public.redeem_subscription_activation_code(p_school_id uuid,p_code text)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare
 v_activation public.subscription_activation_codes%rowtype;
 v_invoice public.subscription_invoices%rowtype;
 v_sub public.school_subscriptions%rowtype;
 v_hash text;
begin
 if auth.uid() is null or not exists(
   select 1 from public.school_memberships m
   where m.school_id=p_school_id and m.user_id=auth.uid() and m.status='active'
     and m.role in ('school_admin','bursar')
 ) then raise exception 'School administrator or bursar access required'; end if;
 v_hash:=encode(digest(upper(trim(coalesce(p_code,''))),'sha256'),'hex');
 select * into v_activation from public.subscription_activation_codes
  where school_id=p_school_id and code_hash=v_hash for update;
 if not found then raise exception 'Invalid activation code for this school'; end if;
 if v_activation.redeemed_at is not null then raise exception 'Activation code has already been used'; end if;
 if v_activation.expires_at<now() then raise exception 'Activation code has expired. Contact JengaEdu support'; end if;
 select * into v_invoice from public.subscription_invoices where id=v_activation.invoice_id for update;
 if not found or v_invoice.status<>'paid' or v_invoice.school_id<>p_school_id
    or v_invoice.amount_paid<4000 then raise exception 'Verified full payment invoice is unavailable'; end if;
 select * into v_sub from public.school_subscriptions where school_id=p_school_id for update;
 if not found then raise exception 'School subscription record not found'; end if;
 update public.subscription_activation_codes
   set redeemed_at=now(),redeemed_by=auth.uid() where id=v_activation.id;
 update public.school_subscriptions
   set status='active', current_period_start=v_invoice.period_start,
       current_period_end=v_invoice.period_end, grace_ends_at=null,
       activated_at=now(), suspended_at=null, updated_at=now()
   where id=v_sub.id;
 return jsonb_build_object('success',true,'period_start',v_invoice.period_start,'period_end',v_invoice.period_end);
end $$;

-- Database/RLS gate: normal school data is accessible only while a paid term is current.
create or replace function public.is_active_school_member(target_school uuid)
returns boolean language sql stable security definer set search_path=public,auth,pg_temp as $$
 select auth.uid() is not null and exists(
   select 1 from public.school_memberships m
   join public.schools s on s.id=m.school_id
   join public.school_subscriptions sub on sub.school_id=s.id
   where m.school_id=target_school and m.user_id=auth.uid()
     and m.status='active' and s.status='active'
     and sub.status='active' and sub.current_period_end>now()
 );
$$;

revoke all on function public.create_subscription_invoice(uuid) from public,anon;
revoke all on function public.redeem_subscription_activation_code(uuid,text) from public,anon;
revoke all on function public.is_active_school_member(uuid) from public,anon;
grant execute on function public.create_subscription_invoice(uuid) to authenticated;
grant execute on function public.redeem_subscription_activation_code(uuid,text) to authenticated;
grant execute on function public.is_active_school_member(uuid) to authenticated;

commit;
