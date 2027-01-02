-- JengaEdu: recover staff membership when Supabase invite redirects without
-- preserving the invitation query parameter. The invitation ID is stored in
-- Auth user metadata by the invite-staff Edge Function; this RPC independently
-- verifies the signed-in email against the pending invitation.
alter table public.school_invitations
  add column if not exists accepted_by uuid references auth.users(id) on delete set null;

create or replace function public.accept_school_invitation_by_id(p_invitation_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_inv public.school_invitations%rowtype;
  v_email text;
  v_newly_accepted boolean := false;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select lower(email) into v_email from auth.users where id = auth.uid();
  select * into v_inv from public.school_invitations where id = p_invitation_id for update;
  if not found then
    raise exception 'The staff invitation record could not be found. Ask the school administrator to send a new invitation.';
  end if;
  if lower(v_inv.email) <> lower(coalesce(v_email, '')) then
    raise exception 'This invitation was sent to a different email address. Sign in using the invited email.';
  end if;
  if v_inv.status = 'pending' and v_inv.expires_at > now() then
    insert into public.school_memberships(school_id, user_id, role, status)
    values(v_inv.school_id, auth.uid(), v_inv.role, 'active')
    on conflict (school_id, user_id) do update set role = excluded.role, status = 'active';
    update public.school_invitations set status = 'accepted', accepted_by = auth.uid() where id = v_inv.id;
    v_newly_accepted := true;
  elsif v_inv.status = 'accepted'
        and (v_inv.accepted_by = auth.uid() or exists (
          select 1 from public.school_memberships m
          where m.school_id = v_inv.school_id and m.user_id = auth.uid()
            and m.role = v_inv.role and m.status = 'active'
        )) then
    v_newly_accepted := false;
  else
    raise exception 'This invitation is no longer valid. Ask the school administrator to send a new invitation.';
  end if;
  return jsonb_build_object('school_id', v_inv.school_id,
    'newly_accepted', v_newly_accepted, 'role', v_inv.role);
end;
$$;
grant execute on function public.accept_school_invitation_by_id(uuid) to authenticated;

create or replace function public.accept_school_invitation(p_token uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_inv public.school_invitations%rowtype;
  v_email text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select lower(email) into v_email from auth.users where id = auth.uid();
  select * into v_inv from public.school_invitations
  where token = p_token and status = 'pending' and expires_at > now() for update;
  if not found then raise exception 'Invitation is invalid or expired'; end if;
  if lower(v_inv.email) <> lower(coalesce(v_email, '')) then
    raise exception 'This invitation belongs to a different email address';
  end if;
  insert into public.school_memberships(school_id, user_id, role, status)
  values(v_inv.school_id, auth.uid(), v_inv.role, 'active')
  on conflict (school_id, user_id) do update set role = excluded.role, status = 'active';
  update public.school_invitations set status = 'accepted', accepted_by = auth.uid() where id = v_inv.id;
  return v_inv.school_id;
end;
$$;
grant execute on function public.accept_school_invitation(uuid) to authenticated;
