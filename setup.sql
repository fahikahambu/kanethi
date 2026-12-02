-- Kanethi database setup. Paste all of this into Supabase → SQL Editor → New query → Run.
-- Open access: no sign-in. Anyone who has the site can read and change the diary.

-- One table holds everything the site saves (places, reviews, names, themes…)
create table if not exists public.kv (
  path text primary key,
  coll text not null,
  id text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create index if not exists kv_coll on public.kv(coll);

alter table public.kv enable row level security;
drop policy if exists "open read" on public.kv;
drop policy if exists "open write" on public.kv;
create policy "open read"  on public.kv for select to anon, authenticated using (true);
create policy "open write" on public.kv for all    to anon, authenticated using (true) with check (true);
grant select, insert, update, delete on public.kv to anon, authenticated;

-- live updates between your two phones
alter table public.kv replica identity full;
do $$ begin
  alter publication supabase_realtime add table public.kv;
exception when duplicate_object then null; end $$;

-- Photo & logo storage
insert into storage.buckets (id, name, public) values ('photos','photos', true) on conflict (id) do nothing;
drop policy if exists "open upload" on storage.objects;
drop policy if exists "open delete" on storage.objects;
create policy "open upload" on storage.objects for insert to anon, authenticated with check (bucket_id = 'photos');
create policy "open delete" on storage.objects for delete to anon, authenticated using (bucket_id = 'photos');
