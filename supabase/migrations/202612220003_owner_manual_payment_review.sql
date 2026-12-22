-- JengaEdu: consistent manual M-Pesa payment submission and developer review.
-- Run after 202612220002_platform_owner_full_dashboard.sql.
begin;

alter table public.manual_subscription_payments add column if not exists invoice_id uuid references public.subscription_invoices(id) on delete set null;
alter table public.manual_subscription_payments add column if not exists transaction_code text;
alter table public.manual_subscription_payments add column if not exists mpesa_code text;
alter table public.manual_subscription_payments add column if not exists payer_phone text;
alter table public.manual_subscription_payments add column if not exists recipient_name text default 'Korir Shadrack Kipkemoi';
alter table public.manual_subscription_payments add column if not exists recipient_phone text default '0718134443';
alter table public.manual_subscription_payments add column if not exists verified_by uuid references auth.users(id);
alter table public.manual_subscription_payments add column if not exists verified_at timestamptz;
alter table public.manual_subscription_payments add column if not exists rejection_reason text;
alter table public.manual_subscription_payments add column if not exists reviewed_by uuid references auth.users(id);
alter table public.manual_subscription_payments add column if not exists reviewed_at timestamptz;
alter table public.manual_subscription_payments add column if not exists review_note text;

do $$
begin
  if exists(select 1 from information_schema.columns where table_schema='public' and table_name='manual_subscription_payments' and column_name='transaction_code') then
    update public.manual_subscription_payments
       set mpesa_code=coalesce(mpesa_code,transaction_code)
     where mpesa_code is null;
  end if;
  if exists(select 1 from information_schema.columns where table_schema='public' and table_name='manual_subscription_payments' and column_name='mpesa_code') then
    update public.manual_subscription_payments
       set transaction_code=coalesce(transaction_code,mpesa_code)
     where transaction_code is null;
  end if;
end $$;

create unique index if not exists manual_subscription_payments_mpesa_code_owner_uq
  on public.manual_subscription_payments(mpesa_code) where mpesa_code is not null;

create table if not exists public.subscription_activation_codes (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  invoice_id uuid not null references public.subscription_invoices(id) on delete restrict,
  payment_id uuid not null unique references public.manual_subscription_payments(id) on delete restrict,
  code_hash text not null unique,
  expires_at timestamptz not null default now()+interval '30 days',
  redeemed_at timestamptz,
  redeemed_by uuid references auth.users(id),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);
alter table public.subscription_activation_codes enable row level security;

create or replace function public.submit_manual_subscription_payment(
  p_school_id uuid,p_mpesa_code text,p_payer_phone text default null
) returns uuid
language plpgsql security definer set search_path=public,auth,pg_temp
as $$
declare
  v_invoice uuid;
  v_amount numeric(12,2);
  v_id uuid;
  v_code text;
begin
  if auth.uid() is null or not exists(
    select 1 from public.school_memberships m
    where m.school_id=p_school_id and m.user_id=auth.uid()
      and m.status='active' and m.role in ('school_admin','bursar')
  ) then raise exception 'School administrator or bursar access required'; end if;
  v_code:=upper(trim(coalesce(p_mpesa_code,'')));
  if length(v_code)<5 then raise exception 'Enter a valid M-Pesa transaction code'; end if;
  if exists(select 1 from public.manual_subscription_payments p
            where p.mpesa_code=v_code or p.transaction_code=v_code) then
    raise exception 'This M-Pesa transaction code has already been submitted';
  end if;
  v_invoice:=public.create_subscription_invoice(p_school_id);
  select amount_due into v_amount from public.subscription_invoices where id=v_invoice;
  insert into public.manual_subscription_payments(
    school_id,invoice_id,transaction_code,mpesa_code,payer_phone,amount,status,
    submitted_by,recipient_name,recipient_phone,submitted_at
  ) values(
    p_school_id,v_invoice,v_code,v_code,coalesce(nullif(trim(coalesce(p_payer_phone,'')),''),'Not provided'),
    v_amount,'pending',auth.uid(),'Korir Shadrack Kipkemoi','0718134443',now()
  ) returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.submit_manual_subscription_payment(uuid,text,text) from public,anon;
grant execute on function public.submit_manual_subscription_payment(uuid,text,text) to authenticated;

create or replace function public.review_manual_subscription_payment(
  p_payment_id uuid,p_decision text,p_note text default null
) returns text
language plpgsql security definer set search_path=public,auth,pg_temp
as $$
declare
  v_payment public.manual_subscription_payments%rowtype;
  v_invoice public.subscription_invoices%rowtype;
  v_code text;
  v_hash text;
begin
  if auth.uid() is null or not coalesce(public.is_platform_owner(),false) then
    raise exception 'Platform owner access required';
  end if;
  if p_decision not in ('verify','reject') then raise exception 'Decision must be verify or reject'; end if;
  select * into v_payment from public.manual_subscription_payments
   where id=p_payment_id for update;
  if not found then raise exception 'Payment record not found'; end if;
  if v_payment.status<>'pending' then raise exception 'This payment has already been reviewed'; end if;

  if p_decision='reject' then
    update public.manual_subscription_payments
       set status='rejected',verified_by=auth.uid(),verified_at=now(),
           reviewed_by=auth.uid(),reviewed_at=now(),
           rejection_reason=nullif(trim(coalesce(p_note,'')),''),
           review_note=nullif(trim(coalesce(p_note,'')),'')
     where id=p_payment_id;
    return '';
  end if;

  if v_payment.invoice_id is null then
    raise exception 'This payment has no invoice linked. Contact the developer before approving it.';
  end if;
  select * into v_invoice from public.subscription_invoices
   where id=v_payment.invoice_id and school_id=v_payment.school_id for update;
  if not found then raise exception 'Linked school invoice was not found'; end if;
  if v_invoice.status='paid' then raise exception 'This invoice is already marked paid'; end if;
  if v_payment.amount<>v_invoice.amount_due then
    raise exception 'Submitted amount does not match the invoice amount. Check the transaction before approval.';
  end if;

  update public.subscription_invoices
     set status='paid',amount_paid=amount_due,paid_at=now()
   where id=v_invoice.id;

  update public.manual_subscription_payments
     set status='verified',verified_by=auth.uid(),verified_at=now(),
         reviewed_by=auth.uid(),reviewed_at=now(),
         rejection_reason=null,review_note=nullif(trim(coalesce(p_note,'')),'')
   where id=p_payment_id;

  v_code:='JENGA-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,12));
  v_hash:=encode(digest(upper(trim(v_code)),'sha256'),'hex');
  insert into public.subscription_activation_codes(
    school_id,invoice_id,payment_id,code_hash,expires_at,created_by
  ) values(v_payment.school_id,v_invoice.id,v_payment.id,v_hash,now()+interval '30 days',auth.uid());
  return v_code;
end;
$$;
revoke all on function public.review_manual_subscription_payment(uuid,text,text) from public,anon;
grant execute on function public.review_manual_subscription_payment(uuid,text,text) to authenticated;

commit;
