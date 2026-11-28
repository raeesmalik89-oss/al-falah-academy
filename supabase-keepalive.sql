-- Keep-alive heartbeat for the Supabase free tier.
--
-- Why this exists: the free tier pauses a project after ~7 days of no real
-- database activity. A plain anon REST read of an RLS-protected table returns
-- HTTP 200 but an empty result (RLS filters every row), and Supabase does NOT
-- count that as activity -- so the project pauses anyway.
--
-- This creates a tiny function that performs a genuine UPDATE (a real write)
-- every time it is called, which reliably registers as database activity.
-- It exposes no data: anon can only bump a timestamp, nothing else.
--
-- Apply this ONCE in the Supabase SQL Editor AFTER the project is restored.

-- 1. A single-row heartbeat table.
create table if not exists public.keepalive (
  id        int primary key default 1,
  last_ping timestamptz not null default now(),
  constraint keepalive_single_row check (id = 1)
);

insert into public.keepalive (id) values (1)
  on conflict (id) do nothing;

-- 2. A function that does a real write and returns the new timestamp.
--    security definer lets anon run it without any direct table grants.
create or replace function public.ping()
returns timestamptz
language sql
security definer
set search_path = public
as $$
  update public.keepalive
     set last_ping = now()
   where id = 1
  returning last_ping;
$$;

-- 3. Only the ping() function is callable by anon -- the table stays locked.
revoke all on function public.ping() from public;
grant execute on function public.ping() to anon;

-- Lock the table down (no direct anon/authenticated access).
alter table public.keepalive enable row level security;
