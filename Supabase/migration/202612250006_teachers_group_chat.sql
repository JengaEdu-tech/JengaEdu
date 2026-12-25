-- JengaEdu Teachers Chat: one shared group plus private one-to-one messages.
-- Run after 202612250005_teachers_community.sql.
-- Backfill public-safe teacher profiles for accounts created before the profile trigger.
insert into public.community_profiles(id,display_name)
select u.id,coalesce(nullif(u.raw_user_meta_data->>'display_name',''),nullif(u.raw_user_meta_data->>'full_name',''),split_part(coalesce(u.email,''),'@',1),'Community member')
from auth.users u
on conflict(id) do nothing;
create table if not exists public.community_group_chat_messages (
 id uuid primary key default gen_random_uuid(),
 sender_id uuid not null references auth.users(id) on delete cascade,
 body text not null check (char_length(body) between 1 and 4000),
 created_at timestamptz not null default now(),
 edited_at timestamptz,
 deleted_at timestamptz
);
create index if not exists community_group_chat_messages_created_idx on public.community_group_chat_messages(created_at desc);
alter table public.community_group_chat_messages enable row level security;
drop policy if exists "authenticated teachers read main chat" on public.community_group_chat_messages;
create policy "authenticated teachers read main chat" on public.community_group_chat_messages for select to authenticated using (true);
drop policy if exists "teachers send own main chat messages" on public.community_group_chat_messages;
create policy "teachers send own main chat messages" on public.community_group_chat_messages for insert to authenticated with check (sender_id = auth.uid());
drop policy if exists "authors edit own main chat messages" on public.community_group_chat_messages;
create policy "authors edit own main chat messages" on public.community_group_chat_messages for update to authenticated using (sender_id = auth.uid()) with check (sender_id = auth.uid());
drop policy if exists "authors delete own main chat messages" on public.community_group_chat_messages;
create policy "authors delete own main chat messages" on public.community_group_chat_messages for delete to authenticated using (sender_id = auth.uid());
do $$ begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  begin alter publication supabase_realtime add table public.community_group_chat_messages; exception when duplicate_object then null; when others then null; end;
 end if;
end $$;
