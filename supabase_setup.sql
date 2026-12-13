-- Run this once in Supabase: SQL Editor > New query > paste > Run

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null,
  avatar_url text,
  bio text,
  shows int default 0,
  episodes int default 0,
  movies int default 0,
  created_at timestamptz default now()
);

create table if not exists public.follows (
  follower uuid references public.profiles(id) on delete cascade,
  following uuid references public.profiles(id) on delete cascade,
  created_at timestamptz default now(),
  primary key (follower, following),
  check (follower <> following)
);

alter table public.profiles enable row level security;
alter table public.follows enable row level security;

create policy "profiles readable" on public.profiles for select using (true);
create policy "own profile insert" on public.profiles for insert with check (auth.uid() = id);
create policy "own profile update" on public.profiles for update using (auth.uid() = id);

create policy "follows readable" on public.follows for select using (true);
create policy "follow as self" on public.follows for insert with check (auth.uid() = follower);
create policy "unfollow as self" on public.follows for delete using (auth.uid() = follower);

insert into storage.buckets (id, name, public) values ('avatars', 'avatars', true)
on conflict (id) do nothing;

create policy "avatars public read" on storage.objects for select using (bucket_id = 'avatars');
create policy "avatars upload own" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and name like auth.uid()::text || '.%');
create policy "avatars update own" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and name like auth.uid()::text || '.%');
