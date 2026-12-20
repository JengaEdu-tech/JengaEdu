-- JengaEdu manual M-Pesa subscription payments.
-- Daraja/STK Push is intentionally not enabled. School fee transactions are separate.
begin;

update public.subscription_plans
set name='JengaEdu School Termly', monthly_amount=3500, trial_days=60, is_active=true
where id='school-monthly';

-- Keep the first-term referral reward at 50% of the new KSh 3,500 price.
alter table public.referral_rewards alter column reward_amount set default 1750;
alter table public.referral_rewards drop constraint if exists referral_rewards_reward_amount_check;
alter table public.referral_rewards add constraint referral_rewards_reward_amount_check check (reward_amount > 0);

create table if not exists public.manual_subscription_payments (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  invoice_id uuid references public.subscription_invoices(id) on delete set null,
  transaction_code text not null unique,
  payer_phone text not null,
  amount numeric(12,2) not null default 3500 check(amount=3500),
  recipient_name text not null default 'Korir Shadrack Kipkemoi',
  recipient_phone text not null default '0718134443',
  status text not null default 'pending' check(status in ('pending','verified','rejected')),
  submitted_by uuid not null references auth.users(id),
  reviewed_by uuid references auth.users(id),
  review_note text,
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create index if not exists manual_subscription_payments_school_idx
 on public.manual_subscription_payments(school_id, submitted_at desc);
alter table public.manual_subscription_payments enable row level security;

drop policy if exists manual_subscription_payments_school_submit on public.manual_subscription_payments;
create policy manual_subscription_payments_school_submit
 on public.manual_subscription_payments for insert to authenticated
 with check (
  submitted_by=auth.uid()
  and status='pending'
  and amount=3500
  and recipient_phone='0718134443'
  and exists (
   select 1 from public.school_memberships m
   where m.school_id=manual_subscription_payments.school_id
     and m.user_id=auth.uid()
     and m.role in ('school_admin','bursar')
  )
 );

drop policy if exists manual_subscription_payments_school_read on public.manual_subscription_payments;
create policy manual_subscription_payments_school_read
 on public.manual_subscription_payments for select to authenticated
 using (
  exists (
   select 1 from public.school_memberships m
   where m.school_id=manual_subscription_payments.school_id and m.user_id=auth.uid()
  )
  or exists (select 1 from public.platform_admins a where a.user_id=auth.uid())
 );

drop policy if exists manual_subscription_payments_owner_update on public.manual_subscription_payments;
create policy manual_subscription_payments_owner_update
 on public.manual_subscription_payments for update to authenticated
 using (exists (select 1 from public.platform_admins a where a.user_id=auth.uid()))
 with check (exists (select 1 from public.platform_admins a where a.user_id=auth.uid()));

grant select, insert, update on public.manual_subscription_payments to authenticated;

create or replace function public.queue_first_term_referral_reward()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare r public.school_referrals%rowtype; p public.referral_partners%rowtype;
begin
 if new.status='paid' and old.status is distinct from 'paid' then
  if exists(select 1 from public.subscription_invoices i where i.school_id=new.school_id and i.status='paid' and i.id<>new.id) then return new; end if;
  select * into r from public.school_referrals where school_id=new.school_id and status='registered' for update;
  if found then
   select * into p from public.referral_partners where id=r.partner_id;
   if found then
    insert into public.referral_rewards(school_id,referral_id,invoice_id,partner_id,reward_amount,payout_phone)
    values(new.school_id,r.id,new.id,p.id,1750,p.mpesa_phone) on conflict do nothing;
    update public.school_referrals set status='qualified' where id=r.id;
   end if;
  end if;
 end if;
 return new;
end $$;

commit;
