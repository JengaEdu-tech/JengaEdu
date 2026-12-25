-- JengaEdu Teachers Community: open membership for all educators and education supporters.
-- Apply once in the Supabase SQL Editor. Uses the existing Supabase Auth project.
create extension if not exists pgcrypto;

create table if not exists public.community_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Community member' check (char_length(display_name) between 1 and 100),
  county text not null default '' check (char_length(county) <= 80),
  school_name text not null default '' check (char_length(school_name) <= 140),
  interests text not null default '' check (char_length(interests) <= 250),
  bio text not null default '' check (char_length(bio) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.community_touch_updated_at()
returns trigger language plpgsql as $$ begin new.updated_at=now(); return new; end $$;
drop trigger if exists community_profiles_touch on public.community_profiles;
create trigger community_profiles_touch before update on public.community_profiles
for each row execute function public.community_touch_updated_at();

create or replace function public.community_create_profile_for_new_user()
returns trigger language plpgsql security definer set search_path=public,auth as $$
begin
  insert into public.community_profiles(id,display_name)
  values(new.id,coalesce(nullif(new.raw_user_meta_data->>'display_name',''),nullif(new.raw_user_meta_data->>'full_name',''),split_part(new.email,'@',1),'Community member'))
  on conflict(id) do nothing;
  return new;
end $$;
drop trigger if exists community_auth_user_profile on auth.users;
create trigger community_auth_user_profile after insert on auth.users
for each row execute function public.community_create_profile_for_new_user();

create table if not exists public.community_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check(char_length(name) between 2 and 100),
  description text not null default '' check(char_length(description)<=600),
  category text not null default 'General interest' check(char_length(category)<=60),
  is_private boolean not null default false,
  is_archived boolean not null default false,
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.community_group_members (
  group_id uuid not null references public.community_groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check(role in ('admin','moderator','member')),
  joined_at timestamptz not null default now(),
  primary key(group_id,user_id)
);
create index if not exists community_group_members_user_idx on public.community_group_members(user_id);

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users(id) on delete cascade,
  group_id uuid references public.community_groups(id) on delete cascade,
  body text not null check(char_length(body) between 1 and 8000),
  category text not null default 'General discussion' check(char_length(category)<=80),
  status text not null default 'published' check(status in ('published','hidden','removed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists community_posts_feed_idx on public.community_posts(created_at desc) where group_id is null and status='published';
create index if not exists community_posts_group_idx on public.community_posts(group_id,created_at desc) where status='published';

create table if not exists public.community_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.community_posts(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  body text not null check(char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists community_comments_post_idx on public.community_comments(post_id,created_at);

create table if not exists public.community_post_reactions (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.community_posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  reaction text not null default 'like' check(reaction in ('like','helpful','celebrate')),
  created_at timestamptz not null default now(),
  unique(post_id,user_id,reaction)
);

create table if not exists public.community_direct_messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  body text not null check(char_length(body) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at timestamptz,
  check(sender_id<>recipient_id)
);
create index if not exists community_dm_sender_idx on public.community_direct_messages(sender_id,created_at desc);
create index if not exists community_dm_recipient_idx on public.community_direct_messages(recipient_id,created_at desc);

-- Exact-email lookup returns public profile fields only; email addresses are never exposed in profile rows.
create or replace function public.community_find_member_by_email(p_email text)
returns table(id uuid,display_name text,county text)
language sql stable security definer set search_path=public,auth as $$
  select p.id,p.display_name,p.county
  from auth.users u join public.community_profiles p on p.id=u.id
  where lower(u.email)=lower(trim(p_email)) and u.id<>auth.uid()
  limit 1;
$$;
revoke all on function public.community_find_member_by_email(text) from public;
grant execute on function public.community_find_member_by_email(text) to authenticated;


-- SECURITY DEFINER helpers avoid recursive RLS policies between groups and memberships.
create or replace function public.community_is_group_member(p_group_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.community_group_members m where m.group_id=p_group_id and m.user_id=auth.uid());
$$;
create or replace function public.community_can_view_group(p_group_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.community_groups g where g.id=p_group_id and g.is_archived=false and (not g.is_private or g.created_by=auth.uid() or public.community_is_group_member(g.id)));
$$;
revoke all on function public.community_is_group_member(uuid) from public;
revoke all on function public.community_can_view_group(uuid) from public;
grant execute on function public.community_is_group_member(uuid) to authenticated;
grant execute on function public.community_can_view_group(uuid) to authenticated;

alter table public.community_profiles enable row level security;
alter table public.community_groups enable row level security;
alter table public.community_group_members enable row level security;
alter table public.community_posts enable row level security;
alter table public.community_comments enable row level security;
alter table public.community_post_reactions enable row level security;
alter table public.community_direct_messages enable row level security;

drop policy if exists "community profiles readable" on public.community_profiles;
create policy "community profiles readable" on public.community_profiles for select to authenticated using(true);
drop policy if exists "users manage own community profile" on public.community_profiles;
create policy "users manage own community profile" on public.community_profiles for insert to authenticated with check(id=auth.uid());
create policy "users update own community profile" on public.community_profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());

drop policy if exists "members read open and joined groups" on public.community_groups;
create policy "members read open and joined groups" on public.community_groups for select to authenticated using(public.community_can_view_group(id));
drop policy if exists "authenticated users create groups" on public.community_groups;
create policy "authenticated users create groups" on public.community_groups for insert to authenticated with check(created_by=auth.uid());
drop policy if exists "group creators update groups" on public.community_groups;
create policy "group creators update groups" on public.community_groups for update to authenticated using(created_by=auth.uid()) with check(created_by=auth.uid());

drop policy if exists "members view group memberships" on public.community_group_members;
create policy "members view group memberships" on public.community_group_members for select to authenticated using(public.community_can_view_group(group_id));
drop policy if exists "join open groups or creator adds members" on public.community_group_members;
create policy "join open groups or creator adds members" on public.community_group_members for insert to authenticated with check((user_id=auth.uid() and exists(select 1 from public.community_groups g where g.id=group_id and not g.is_private and g.is_archived=false)) or exists(select 1 from public.community_groups g where g.id=group_id and g.created_by=auth.uid()));
drop policy if exists "leave groups or creator removes members" on public.community_group_members;
create policy "leave groups or creator removes members" on public.community_group_members for delete to authenticated using(user_id=auth.uid() or exists(select 1 from public.community_groups g where g.id=group_id and g.created_by=auth.uid()));

-- Public feed is visible to signed-in members; group posts require group membership.
drop policy if exists "members read published community posts" on public.community_posts;
create policy "members read published community posts" on public.community_posts for select to authenticated using(status='published' and (group_id is null or public.community_is_group_member(group_id)));
drop policy if exists "members create own community posts" on public.community_posts;
create policy "members create own community posts" on public.community_posts for insert to authenticated with check(author_id=auth.uid() and (group_id is null or public.community_is_group_member(group_id)));
drop policy if exists "authors delete own community posts" on public.community_posts;
create policy "authors delete own community posts" on public.community_posts for delete to authenticated using(author_id=auth.uid());

drop policy if exists "members read comments on visible posts" on public.community_comments;
create policy "members read comments on visible posts" on public.community_comments for select to authenticated using(exists(select 1 from public.community_posts p where p.id=post_id and p.status='published' and (p.group_id is null or public.community_is_group_member(p.group_id))));
drop policy if exists "members comment as themselves" on public.community_comments;
create policy "members comment as themselves" on public.community_comments for insert to authenticated with check(author_id=auth.uid() and exists(select 1 from public.community_posts p where p.id=post_id and p.status='published' and (p.group_id is null or public.community_is_group_member(p.group_id))));
drop policy if exists "authors delete own comments" on public.community_comments;
create policy "authors delete own comments" on public.community_comments for delete to authenticated using(author_id=auth.uid());

drop policy if exists "members read reactions on visible posts" on public.community_post_reactions;
create policy "members read reactions on visible posts" on public.community_post_reactions for select to authenticated using(exists(select 1 from public.community_posts p where p.id=post_id and p.status='published' and (p.group_id is null or public.community_is_group_member(p.group_id))));
drop policy if exists "members react as themselves" on public.community_post_reactions;
create policy "members react as themselves" on public.community_post_reactions for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from public.community_posts p where p.id=post_id and p.status='published' and (p.group_id is null or public.community_is_group_member(p.group_id))));
drop policy if exists "members remove own reactions" on public.community_post_reactions;
create policy "members remove own reactions" on public.community_post_reactions for delete to authenticated using(user_id=auth.uid());

drop policy if exists "participants read their direct messages" on public.community_direct_messages;
create policy "participants read their direct messages" on public.community_direct_messages for select to authenticated using(sender_id=auth.uid() or recipient_id=auth.uid());
drop policy if exists "members send direct messages" on public.community_direct_messages;
create policy "members send direct messages" on public.community_direct_messages for insert to authenticated with check(sender_id=auth.uid() and exists(select 1 from auth.users u where u.id=recipient_id));
drop policy if exists "recipients mark messages read" on public.community_direct_messages;
create policy "recipients mark messages read" on public.community_direct_messages for update to authenticated using(recipient_id=auth.uid()) with check(recipient_id=auth.uid());

-- Realtime publication for live discussions and incoming messages. Safe to rerun.
do $$ begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    begin alter publication supabase_realtime add table public.community_posts; exception when duplicate_object then null; when others then null; end;
    begin alter publication supabase_realtime add table public.community_direct_messages; exception when duplicate_object then null; when others then null; end;
  end if;
end $$;
