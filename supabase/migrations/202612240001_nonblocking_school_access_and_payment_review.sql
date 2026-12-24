-- JengaEdu V8 production correction (24 Dec 2026)
-- Subscription payments are voluntary/support contributions and must never gate
-- access to an otherwise active school membership. School and tenant security
-- remain enforced by school_memberships + schools.status and existing RLS.
-- Also records verified manual payments directly; no school activation code is used.
-- Additive and data-preserving: no school, learner, invoice or payment rows are deleted.
begin;

-- RLS policies across JengaEdu call this helper. Remove only the subscription
-- condition; retain authenticated membership and active-school checks.
create or replace function public.is_active_school_member(target_school uuid)
returns boolean
language sql
stable
security definer
set search_path=public,auth,pg_temp
as $$
  select auth.uid() is not null and exists (
    select 1
      from public.school_memberships m
      join public.schools s on s.id=m.school_id
     where m.school_id=target_school
       and m.user_id=auth.uid()
       and m.status='active'
       and s.status='active'
  );
$$;
revoke all on function public.is_active_school_member(uuid) from public,anon;
grant execute on function public.is_active_school_member(uuid) to authenticated;

-- If the developer reactivates a previously suspended school, restore its
-- contribution ledger to payment-pending so the school can submit a reference.
-- This does not grant school access by itself; active membership + school status do.
create or replace function public.ensure_school_subscription()
returns trigger
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare v_plan public.subscription_plans%rowtype;
begin
  select * into v_plan
    from public.subscription_plans
   where id='school-monthly' and is_active;
  if not found then
    raise exception 'JengaEdu termly subscription plan is not configured';
  end if;

  if tg_op='INSERT' then
    insert into public.school_subscriptions(school_id,plan_id,status)
    values(new.id,v_plan.id,'pending_approval')
    on conflict(school_id) do nothing;
  elsif new.status in ('suspended','rejected') then
    update public.school_subscriptions
       set status='suspended', suspended_at=coalesce(suspended_at,now()), updated_at=now()
     where school_id=new.id and status not in ('cancelled','suspended');
  elsif old.status is distinct from new.status and new.status='active' then
    insert into public.school_subscriptions(school_id,plan_id,status)
    values(new.id,v_plan.id,'pending_approval')
    on conflict(school_id) do nothing;
    update public.school_subscriptions
       set status='pending_approval', suspended_at=null, updated_at=now()
     where school_id=new.id and status='suspended';
  end if;
  return new;
end;
$$;

-- Verify the M-Pesa receipt in the developer portal. Mark the invoice and
-- subscription ledger as paid for reporting, but do not create or require a code.
create or replace function public.review_manual_subscription_payment(
  p_payment_id uuid,
  p_decision text,
  p_note text default null
) returns text
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare
  v_payment public.manual_subscription_payments%rowtype;
  v_invoice public.subscription_invoices%rowtype;
begin
  if auth.uid() is null or not coalesce(public.is_platform_owner(),false) then
    raise exception 'Platform owner access required';
  end if;
  if p_decision not in ('verify','reject') then
    raise exception 'Decision must be verify or reject';
  end if;

  select * into v_payment
    from public.manual_subscription_payments
   where id=p_payment_id
   for update;
  if not found then raise exception 'Payment record not found'; end if;
  if v_payment.status<>'pending' then
    raise exception 'This payment has already been reviewed';
  end if;

  if p_decision='reject' then
    update public.manual_subscription_payments
       set status='rejected',
           verified_by=auth.uid(), verified_at=now(),
           reviewed_by=auth.uid(), reviewed_at=now(),
           rejection_reason=nullif(trim(coalesce(p_note,'')),''),
           review_note=nullif(trim(coalesce(p_note,'')),'')
     where id=p_payment_id;
    return 'rejected';
  end if;

  if v_payment.invoice_id is null then
    raise exception 'This payment has no invoice linked. Contact the developer before approving it.';
  end if;
  select * into v_invoice
    from public.subscription_invoices
   where id=v_payment.invoice_id
     and school_id=v_payment.school_id
   for update;
  if not found then raise exception 'Linked school invoice was not found'; end if;
  if v_invoice.status='paid' then raise exception 'This invoice is already marked paid'; end if;
  if v_payment.amount<>v_invoice.amount_due then
    raise exception 'Submitted amount does not match the invoice amount. Check the transaction before approval.';
  end if;

  update public.subscription_invoices
     set status='paid', amount_paid=amount_due, paid_at=now()
   where id=v_invoice.id;

  update public.manual_subscription_payments
     set status='verified',
         verified_by=auth.uid(), verified_at=now(),
         reviewed_by=auth.uid(), reviewed_at=now(),
         rejection_reason=null,
         review_note=nullif(trim(coalesce(p_note,'')),'')
   where id=p_payment_id;

  update public.school_subscriptions
     set status='active',
         current_period_start=v_invoice.period_start,
         current_period_end=v_invoice.period_end,
         grace_ends_at=null,
         activated_at=coalesce(activated_at,now()),
         suspended_at=null,
         updated_at=now()
   where school_id=v_payment.school_id;

  return 'verified';
end;
$$;
revoke all on function public.review_manual_subscription_payment(uuid,text,text) from public,anon;
grant execute on function public.review_manual_subscription_payment(uuid,text,text) to authenticated;

commit;
