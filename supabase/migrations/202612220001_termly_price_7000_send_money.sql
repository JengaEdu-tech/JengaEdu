-- JengaEdu: KSh 7,000 per school per term; manual M-Pesa Send Money.
-- Apply after the existing paid-only subscription migrations.
-- Preserves existing schools, learners and payment history.
begin;

update public.subscription_plans
set name='JengaEdu School Termly', monthly_amount=7000, trial_days=0, is_active=true
where id='school-monthly';

update public.subscription_invoices
set amount_due=7000,
    description='JengaEdu school subscription — academic term'
where status in ('unpaid','pending');

do $$
declare c record;
begin
  if to_regclass('public.manual_subscription_payments') is not null then
    for c in
      select conname from pg_constraint
      where conrelid='public.manual_subscription_payments'::regclass
        and contype='c' and pg_get_constraintdef(oid) ilike '%amount%'
    loop
      execute format('alter table public.manual_subscription_payments drop constraint %I', c.conname);
    end loop;
    alter table public.manual_subscription_payments alter column amount set default 7000;
  end if;
end $$;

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
 select * into v_sub from public.school_subscriptions
 where school_id=p_school_id for update;
 if not found or v_sub.status in ('cancelled','suspended') then
   raise exception 'Subscription is not available for payment'; end if;
 select * into v_plan from public.subscription_plans
 where id=v_sub.plan_id and is_active;
 if not found then raise exception 'Subscription plan unavailable'; end if;
 select id into v_invoice from public.subscription_invoices
 where school_id=p_school_id and status in ('unpaid','pending')
 order by created_at desc limit 1;
 if v_invoice is not null then
   update public.subscription_invoices set amount_due=7000,
     description='JengaEdu school subscription — academic term' where id=v_invoice;
   return v_invoice;
 end if;
 v_start:=greatest(coalesce(v_sub.current_period_end,'-infinity'::timestamptz),now());
 v_end:=v_start+interval '3 months';
 v_number:='JEG-'||to_char(now(),'YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 insert into public.subscription_invoices(
   school_id,subscription_id,invoice_number,description,amount_due,period_start,period_end,status
 ) values(
   p_school_id,v_sub.id,v_number,'JengaEdu school subscription — academic term',
   7000,v_start,v_end,'unpaid'
 ) returning id into v_invoice;
 return v_invoice;
end $$;

revoke all on function public.create_subscription_invoice(uuid) from public,anon;
grant execute on function public.create_subscription_invoice(uuid) to authenticated;
commit;
