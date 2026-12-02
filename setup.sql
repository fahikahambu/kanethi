-- Kanethi database setup. Paste all of this into Supabase → SQL Editor → New query → Run.
-- 1) Who may use the site: put your two email addresses here.
create table if not exists public.allowed_emails (email text primary key);
insert into public.allowed_emails(email) values
  ('YOUR_EMAIL@example.com'),
  ('HER_EMAIL@example.com')
on conflict do nothing;

-- 2) One table holds everything the site saves (places, reviews, names, themes…)
create table if not exists public.kv (
  path text primary key,
  coll text not null,
  id text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create index if not exists kv_coll on public.kv(coll);

create or replace function public.is_member() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.allowed_emails a where lower(a.email) = lower(auth.jwt() ->> 'email'));
$$;

alter table public.kv enable row level security;
drop policy if exists "members read" on public.kv;
drop policy if exists "members write" on public.kv;
create policy "members read"  on public.kv for select using (public.is_member());
create policy "members write" on public.kv for all    using (public.is_member()) with check (public.is_member());
alter table public.allowed_emails enable row level security;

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
