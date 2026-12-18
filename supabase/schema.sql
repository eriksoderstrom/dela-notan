-- Dela notan: database, access rules and photo storage.
-- Run the whole file in Supabase > SQL Editor. It is safe to run again.
-- Create the shared family login (Authentication > Users > Add user) BEFORE running it:
-- the last statement gives every login that exists right now access to the receipts.

-- Who may use the page. Only this script (run by you in the SQL Editor) can add rows.
create table if not exists public.family (
  user_id uuid primary key references auth.users (id) on delete cascade
);

create table if not exists public.receipts (
  id text primary key check (id ~ '^[A-Za-z0-9_-]{1,64}$'),
  data jsonb not null check (jsonb_typeof(data) = 'object' and octet_length(data::text) < 200000),
  updated_at timestamptz not null default now()
);

create table if not exists public.rates (
  date date primary key,
  rate numeric not null check (rate > 5 and rate < 30),
  src text
);

-- One row per scan, so the scan function can cap how many run per day.
create table if not exists public.scan_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  user_id uuid not null default auth.uid()
);
create index if not exists scan_log_at on public.scan_log (at);

-- Lives in a schema the public API does not expose, so it can only be used by the rules below.
create schema if not exists private;
create or replace function private.is_family() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.family where user_id = (select auth.uid()));
$$;

-- Merge b into a: objects merge key by key, anything else (arrays, numbers, null) replaces.
create or replace function public.jsonb_deep_merge(a jsonb, b jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  k text;
  v jsonb;
  result jsonb := a;
begin
  if jsonb_typeof(a) is distinct from 'object' or jsonb_typeof(b) is distinct from 'object' then
    return b;
  end if;
  for k, v in select * from jsonb_each(b) loop
    if result ? k then
      result := jsonb_set(result, array[k], public.jsonb_deep_merge(result -> k, v));
    else
      result := result || jsonb_build_object(k, v);
    end if;
  end loop;
  return result;
end;
$$;

-- Change some fields of one receipt in a single step, so two phones marking rows
-- at the same moment never overwrite each other.
create or replace function public.patch_receipt(rid text, patch jsonb) returns void
language plpgsql security invoker set search_path = '' as $$
begin
  update public.receipts
     set data = public.jsonb_deep_merge(data, patch), updated_at = now()
   where id = rid;
  if not found then
    raise exception 'receipt % not found', rid;
  end if;
end;
$$;

alter table public.family enable row level security;
alter table public.receipts enable row level security;
alter table public.rates enable row level security;
alter table public.scan_log enable row level security;

drop policy if exists "own membership" on public.family;
create policy "own membership" on public.family for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "family receipts" on public.receipts;
create policy "family receipts" on public.receipts for all to authenticated
  using (private.is_family()) with check (private.is_family());

drop policy if exists "family rates" on public.rates;
create policy "family rates" on public.rates for all to authenticated
  using (private.is_family()) with check (private.is_family());

drop policy if exists "family scan log read" on public.scan_log;
create policy "family scan log read" on public.scan_log for select to authenticated
  using (private.is_family());
drop policy if exists "family scan log add" on public.scan_log;
create policy "family scan log add" on public.scan_log for insert to authenticated
  with check (private.is_family() and user_id = (select auth.uid()));

-- Signed-in family only; nothing for visitors who are not signed in.
revoke all on public.family, public.receipts, public.rates, public.scan_log from anon;
grant select on public.family to authenticated;
grant select, insert, update, delete on public.receipts, public.rates to authenticated;
grant select, insert on public.scan_log to authenticated;
revoke execute on function public.patch_receipt(text, jsonb) from public, anon;
grant execute on function public.patch_receipt(text, jsonb) to authenticated;
grant usage on schema private to authenticated;
revoke execute on function private.is_family() from public, anon;
grant execute on function private.is_family() to authenticated;
revoke execute on function public.jsonb_deep_merge(jsonb, jsonb) from public, anon;
grant execute on function public.jsonb_deep_merge(jsonb, jsonb) to authenticated;

-- Live updates between phones.
do $$
begin
  if not exists (select 1 from pg_publication_tables
                  where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'receipts') then
    alter publication supabase_realtime add table public.receipts;
  end if;
end $$;

-- Private bucket for receipt photos.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('kvitton', 'kvitton', false, 2097152, array['image/jpeg'])
on conflict (id) do nothing;

drop policy if exists "family photos read" on storage.objects;
create policy "family photos read" on storage.objects for select to authenticated
  using (bucket_id = 'kvitton' and private.is_family());
drop policy if exists "family photos add" on storage.objects;
create policy "family photos add" on storage.objects for insert to authenticated
  with check (bucket_id = 'kvitton' and private.is_family());
drop policy if exists "family photos change" on storage.objects;
create policy "family photos change" on storage.objects for update to authenticated
  using (bucket_id = 'kvitton' and private.is_family()) with check (bucket_id = 'kvitton' and private.is_family());
drop policy if exists "family photos remove" on storage.objects;
create policy "family photos remove" on storage.objects for delete to authenticated
  using (bucket_id = 'kvitton' and private.is_family());

-- Left over from an earlier version of this file.
drop function if exists public.is_family();

-- Give every login that exists right now access. Run this line again if you add a login later.
insert into public.family (user_id) select id from auth.users on conflict do nothing;
