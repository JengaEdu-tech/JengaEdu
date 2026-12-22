-- JengaEdu V2: owner-verified payment -> email OTP -> school admin confirmation -> activation.
-- Additive migration. Existing schools, payment rows, invoices and legacy activation-code rows are preserved.
begin;

create table if not exists public.subscription_activation_otps (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null unique references public.manual_subscription_payments(id) on delete cascade,
  school_id uuid not null references public.schools(id) on delete cascade,
  recipient_email text not null,
  otp_hash text not null,
  expires_at timestamptz not null,
  attempts integer not null default 0 check (attempts between 0 and 5),
  sent_at timestamptz not null default now(),
  verified_at timestamptz,
  verified_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create index if not exists subscription_activation_otps_school_idx
  on public.subscription_activation_otps(school_id, expires_at desc);
alter table public.subscription_activation_otps enable row level security;
revoke all on public.subscription_activation_otps from public, anon, authenticated;

-- Called only by the trusted Edge Function using the service role after the owner has approved.
create or replace function public.create_subscription_activation_otp(
  p_payment_id uuid, p_recipient_email text, p_otp_hash text
) returns uuid
language plpgsql security definer set search_path=public,auth,pg_temp as $$
declare v_payment public.manual_subscription_payments%rowtype; v_id uuid;
begin
  if coalesce(auth.role(),'') <> 'service_role' then raise exception 'This operation must be performed by the secure activation service'; end if;
  if p_recipient_email is null or p_recipient_email !~* '^[^@ ]+@[^@ ]+[.][^@ ]+$' then raise exception 'A valid administrator email is required'; end if;
  if p_otp_hash is null or length(p_otp_hash)<>64 then raise exception 'Invalid OTP hash'; end if;
  select * into v_payment from public.manual_subscription_payments where id=p_payment_id for update;
  if not found or v_payment.status<>'verified' then raise exception 'Payment must be verified before OTP issuance'; end if;
  insert into public.subscription_activation_otps(payment_id,school_id,recipient_email,otp_hash,expires_at,attempts,sent_at,verified_at,verified_by)
  values(p_payment_id,v_payment.school_id,lower(trim(p_recipient_email)),p_otp_hash,now()+interval '10 minutes',0,now(),null,null)
  on conflict(payment_id) do update set recipient_email=excluded.recipient_email,otp_hash=excluded.otp_hash,
    expires_at=excluded.expires_at,attempts=0,sent_at=now(),verified_at=null,verified_by=null
  returning id into v_id;
  return v_id;
end $$;
revoke all on function public.create_subscription_activation_otp(uuid,text,text) from public,anon,authenticated;
grant execute on function public.create_subscription_activation_otp(uuid,text,text) to service_role;

create or replace function public.confirm_subscription_activation_otp(p_school_id uuid,p_otp_hash text)
returns jsonb language plpgsql security definer set search_path=public,auth,pg_temp as $$
declare v_otp public.subscription_activation_otps%rowtype; v_payment public.manual_subscription_payments%rowtype;
  v_invoice public.subscription_invoices%rowtype; v_sub public.school_subscriptions%rowtype; v_email text;
begin
  if auth.uid() is null then raise exception 'Sign in to the school administrator account'; end if;
  select lower(email) into v_email from auth.users where id=auth.uid();
  if not exists(select 1 from public.school_memberships m where m.school_id=p_school_id and m.user_id=auth.uid()
      and m.status='active' and m.role='school_admin') then
    raise exception 'Only the active school administrator can confirm subscription activation';
  end if;
  select * into v_otp from public.subscription_activation_otps
    where school_id=p_school_id and recipient_email=v_email and verified_at is null
    order by sent_at desc limit 1 for update;
  if not found then raise exception 'No pending activation code was found for this administrator email'; end if;
  if v_otp.expires_at<=now() then raise exception 'This code has expired. Ask JengaEdu to resend a new code'; end if;
  if v_otp.attempts>=5 then raise exception 'Too many incorrect attempts. Ask JengaEdu to resend a new code'; end if;
  if v_otp.otp_hash is distinct from p_otp_hash then
    update public.subscription_activation_otps set attempts=attempts+1 where id=v_otp.id;
    return jsonb_build_object('success',false,'message','Incorrect code. Check the email and try again.');
  end if;
  select * into v_payment from public.manual_subscription_payments where id=v_otp.payment_id for update;
  if not found or v_payment.status<>'verified' then raise exception 'The payment approval is no longer valid'; end if;
  select * into v_invoice from public.subscription_invoices where id=v_payment.invoice_id and school_id=p_school_id for update;
  if not found or v_invoice.status<>'paid' or v_invoice.amount_paid<v_invoice.amount_due then raise exception 'The verified payment invoice is not fully paid'; end if;
  select * into v_sub from public.school_subscriptions where school_id=p_school_id for update;
  if not found then raise exception 'School subscription record not found'; end if;
  update public.subscription_activation_otps set verified_at=now(),verified_by=auth.uid() where id=v_otp.id;
  update public.school_subscriptions set status='active',current_period_start=v_invoice.period_start,
    current_period_end=v_invoice.period_end,grace_ends_at=null,activated_at=now(),suspended_at=null,updated_at=now()
    where id=v_sub.id;
  return jsonb_build_object('success',true,'period_start',v_invoice.period_start,'period_end',v_invoice.period_end,
    'payment_reference',v_payment.mpesa_code);
end $$;
revoke all on function public.confirm_subscription_activation_otp(uuid,text) from public,anon;
grant execute on function public.confirm_subscription_activation_otp(uuid,text) to authenticated;

commit;
