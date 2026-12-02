-- Kanethi database setup. Paste all of this into Supabase → SQL Editor → New query → Run.
-- 1) Your secret code: replace CHANGE-ME below with a code only you two know
--    (a short phrase is best, e.g. "mango sunset 27"). Run this file again any time to change it.
create table if not exists public.app_secret (k text primary key, v text not null);
alter table public.app_secret enable row level security;   -- no policies: nobody can read it from the site
insert into public.app_secret(k, v) values ('code', 'CHANGE-ME')
on conflict (k) do update set v = excluded.v;

-- phones that have typed the right code
create table if not exists public.members (uid uuid primary key, joined_at timestamptz not null default now());
alter table public.members enable row level security;

create or replace function public.is_member() returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (select 1 from public.members m where m.uid = auth.uid());
$$;
create or replace function public.kanethi_is_member() returns boolean
language sql stable security definer set search_path = public as $$ select public.is_member(); $$;

create or replace function public.kanethi_join(code text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return false; end if;
  if exists (select 1 from public.app_secret where k = 'code' and v = code and v <> 'CHANGE-ME') then
    insert into public.members(uid) values (auth.uid()) on conflict do nothing;
    return true;
  end if;
  perform pg_sleep(1);  -- slows down guessing
  return false;
end $$;
revoke all on function public.kanethi_join(text) from public, anon;
grant execute on function public.kanethi_join(text) to authenticated;
grant execute on function public.kanethi_is_member() to authenticated;

-- 2) One table holds everything the site saves (places, reviews, names, themes…)
create table if not exists public.kv (
  path text primary key,
  coll text not null,
  id text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create index if not exists kv_coll on public.kv(coll);

alter table public.kv enable row level security;
drop policy if exists "members read" on public.kv;
drop policy if exists "members write" on public.kv;
create policy "members read"  on public.kv for select using (public.is_member());
create policy "members write" on public.kv for all    using (public.is_member()) with check (public.is_member());

-- live updates between your two phones
alter table public.kv replica identity full;
do $$ begin
  alter publication supabase_realtime add table public.kv;
exception when duplicate_object then null; end $$;

-- 3) Photo & logo storage
insert into storage.buckets (id, name, public) values ('photos','photos', true) on conflict (id) do nothing;
drop policy if exists "members upload" on storage.objects;
drop policy if exists "members delete" on storage.objects;
create policy "members upload" on storage.objects for insert with check (bucket_id = 'photos' and public.is_member());
create policy "members delete" on storage.objects for delete using (bucket_id = 'photos' and public.is_member());
