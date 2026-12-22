-- JengaEdu developer owner dashboard: full school directory, contact details and collections.
-- Apply after the existing multi-school, roles, and subscription migrations.
begin;

alter table public.schools add column if not exists contact_person text;
alter table public.schools add column if not exists contact_email text;
alter table public.schools add column if not exists contact_phone text;

-- Backfill the primary school administrator's contact details from their signup profile.
update public.schools s
set contact_person = coalesce(nullif(s.contact_person,''), nullif(u.raw_user_meta_data->>'full_name','')),
    contact_email = coalesce(nullif(s.contact_email,''), u.email),
    contact_phone = coalesce(nullif(s.contact_phone,''), nullif(u.raw_user_meta_data->>'contact_phone',''), nullif(u.raw_user_meta_data->>'phone',''))
from public.school_memberships m
join auth.users u on u.id=m.user_id
where m.school_id=s.id
  and m.role='school_admin'
  and (s.contact_person is null or s.contact_email is null or s.contact_phone is null);

create or replace function public.platform_owner_dashboard()
returns jsonb
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare
  v_price numeric(12,2) := 7000;
  v_schools jsonb := '[]'::jsonb;
  v_payments jsonb := '[]'::jsonb;
  v_total integer := 0;
  v_active integer := 0;
  v_pending integer := 0;
  v_suspended integer := 0;
  v_paid_schools integer := 0;
  v_unpaid_schools integer := 0;
  v_revenue numeric(14,2) := 0;
  v_expected numeric(14,2) := 0;
  v_pending_payments integer := 0;
  v_manual_paid numeric(14,2) := 0;
begin
  if auth.uid() is null or not coalesce(public.is_platform_owner(),false) then
    raise exception 'Platform owner access required';
  end if;

  select coalesce(monthly_amount,7000) into v_price
  from public.subscription_plans where id='school-monthly';
  v_price := coalesce(v_price,7000);

  select count(*)::int,
         count(*) filter(where status='active')::int,
         count(*) filter(where status='pending')::int,
         count(*) filter(where status='suspended')::int
  into v_total,v_active,v_pending,v_suspended
  from public.schools;

  -- Aggregate verified receipts independently; greatest() avoids counting the same
  -- receipt twice when a verified manual payment has also settled its invoice.
  if to_regclass('public.manual_subscription_payments') is not null then
    execute $q$
      select coalesce(sum((to_jsonb(p)->>'amount')::numeric),0)
      from public.manual_subscription_payments p
      where to_jsonb(p)->>'status'='verified'
    $q$ into v_manual_paid;
  end if;

  with school_finance as (
    select s.id,
      greatest(
        coalesce((select sum(i.amount_paid) from public.subscription_invoices i
                  where i.school_id=s.id and i.status='paid'),0),
        coalesce((select sum((to_jsonb(p)->>'amount')::numeric)
                  from public.manual_subscription_payments p
                  where p.school_id=s.id and to_jsonb(p)->>'status'='verified'),0)
      ) as paid_total,
      exists(select 1 from public.school_subscriptions ss
             where ss.school_id=s.id and ss.status='active'
               and ss.current_period_end>now()) as paid_current_term
    from public.schools s
  )
  select count(*) filter(where paid_current_term),
         count(*) filter(where not paid_current_term),
         coalesce(sum(paid_total),0)
  into v_paid_schools,v_unpaid_schools,v_revenue
  from school_finance;

  v_expected := v_total * v_price;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb)
  into v_schools
  from (
    select s.id,s.name,s.slug,s.school_type,s.county,s.country,s.status,s.created_at,
      coalesce(s.contact_person,admin.full_name) as contact_person,
      coalesce(s.contact_email,admin.email) as contact_email,
      coalesce(s.contact_phone,admin.phone) as contact_phone,
      coalesce(ss.status,'not_configured') as subscription_status,
      (ss.status='active' and ss.current_period_end>now()) as subscription_paid,
      ss.current_period_start,ss.current_period_end as paid_until,
      coalesce(fin.paid_total,0) as total_paid,
      fin.last_payment_at,
      admin.email as admin_email,
      admin.full_name as admin_name
    from public.schools s
    left join public.school_subscriptions ss on ss.school_id=s.id
    left join lateral (
      select
        coalesce(nullif(u.raw_user_meta_data->>'full_name',''),nullif(u.raw_user_meta_data->>'name','')) as full_name,
        u.email,
        coalesce(nullif(u.raw_user_meta_data->>'contact_phone',''),nullif(u.raw_user_meta_data->>'phone','')) as phone
      from public.school_memberships m
      join auth.users u on u.id=m.user_id
      where m.school_id=s.id
      order by case when m.role='school_admin' then 0 else 1 end,m.created_at asc
      limit 1
    ) admin on true
    left join lateral (
      select
        greatest(
          coalesce((select sum(i.amount_paid) from public.subscription_invoices i
                    where i.school_id=s.id and i.status='paid'),0),
          coalesce((select sum((to_jsonb(p)->>'amount')::numeric)
                    from public.manual_subscription_payments p
                    where p.school_id=s.id and to_jsonb(p)->>'status'='verified'),0)
        ) as paid_total,
        greatest(
          coalesce((select max(i.paid_at) from public.subscription_invoices i
                    where i.school_id=s.id and i.status='paid'),'epoch'::timestamptz),
          coalesce((select max((to_jsonb(p)->>'verified_at')::timestamptz)
                    from public.manual_subscription_payments p
                    where p.school_id=s.id and to_jsonb(p)->>'status'='verified'),'epoch'::timestamptz)
        ) as last_payment_at
    ) fin on true
  ) x;

  if to_regclass('public.manual_subscription_payments') is not null then
    execute $q$
      select coalesce(jsonb_agg(row_to_json(x) order by x.submitted_at desc),'[]'::jsonb)
      from (
        select p.id,p.school_id,s.name as school_name,
          coalesce(to_jsonb(p)->>'mpesa_code',to_jsonb(p)->>'transaction_code','') as mpesa_code,
          coalesce(to_jsonb(p)->>'payer_phone','') as payer_phone,
          coalesce((to_jsonb(p)->>'amount')::numeric,0) as amount,
          coalesce(to_jsonb(p)->>'status','pending') as status,
          coalesce((to_jsonb(p)->>'submitted_at')::timestamptz,now()) as submitted_at,
          coalesce((to_jsonb(p)->>'verified_at')::timestamptz,null) as verified_at,
          coalesce(to_jsonb(p)->>'rejection_reason','') as rejection_reason
        from public.manual_subscription_payments p
        join public.schools s on s.id=p.school_id
        order by coalesce((to_jsonb(p)->>'submitted_at')::timestamptz,now()) desc
        limit 500
      ) x
    $q$ into v_payments;

    execute $q$
      select count(*)::int from public.manual_subscription_payments p
      where coalesce(to_jsonb(p)->>'status','pending')='pending'
    $q$ into v_pending_payments;
  end if;

  return jsonb_build_object(
    'schools_total',v_total,'schools_active',v_active,'schools_pending',v_pending,
    'schools_suspended',v_suspended,'schools_paid',v_paid_schools,
    'schools_unpaid',v_unpaid_schools,'revenue_total',coalesce(v_revenue,0),
    'expected_total',coalesce(v_expected,0),
    'outstanding_total',coalesce(v_unpaid_schools,0)*v_price,
    'term_price',v_price,'payments_pending',v_pending_payments,
    'schools',v_schools,'payments',v_payments
  );
end;
$$;

revoke all on function public.platform_owner_dashboard() from public,anon;
grant execute on function public.platform_owner_dashboard() to authenticated;

create or replace function public.set_platform_term_price(p_amount numeric)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
begin
  if auth.uid() is null or not coalesce(public.is_platform_owner(),false) then
    raise exception 'Platform owner access required';
  end if;
  if p_amount is null or p_amount < 1 or p_amount > 1000000 then
    raise exception 'Enter a valid subscription amount';
  end if;
  update public.subscription_plans
     set monthly_amount=p_amount,name='JengaEdu School Termly',is_active=true
   where id='school-monthly';
  if not found then raise exception 'JengaEdu subscription plan was not found'; end if;
  update public.subscription_invoices
     set amount_due=p_amount
   where status in ('unpaid','pending') and amount_paid=0;
end;
$$;
revoke all on function public.set_platform_term_price(numeric) from public,anon;
grant execute on function public.set_platform_term_price(numeric) to authenticated;

commit;
