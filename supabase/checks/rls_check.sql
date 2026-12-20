-- Scout: read-only security check. Changes nothing.
-- Run in the Supabase SQL editor, or: psql "$DATABASE_URL" -f supabase/checks/rls_check.sql

-- 1. Tables in public WITHOUT row level security. Expected: 0 rows.
select c.relname as table_without_rls
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r', 'p')
  and not c.relrowsecurity
order by 1;

-- 2. Tables with RLS on but NO policy (nobody but the service role can use them). Expected: 0 rows.
select c.relname as table_with_rls_but_no_policy
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r', 'p')
  and c.relrowsecurity
  and not exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = c.relname)
order by 1;

-- 3. Every security rule (policy) on public tables.
select
  tablename,
  policyname,
  cmd        as applies_to,
  roles,
  qual       as using_rule,
  with_check as with_check_rule
from pg_policies
where schemaname = 'public'
order by tablename, cmd, policyname;

-- 4. Summary per table: which actions users may do (should match the plan).
select
  c.relname as table_name,
  c.relrowsecurity as rls_on,
  string_agg(p.cmd, ', ' order by p.cmd) as policies
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
left join pg_policies p on p.schemaname = 'public' and p.tablename = c.relname
where n.nspname = 'public' and c.relkind in ('r', 'p')
group by c.relname, c.relrowsecurity
order by 1;

-- 5. The signup trigger that creates a profile row. Expected: 1 row, enabled = 'O', security_definer = true.
select
  t.tgname              as trigger_name,
  tn.nspname || '.' || tc.relname as on_table,
  fn.nspname || '.' || f.proname  as calls_function,
  t.tgenabled           as enabled,          -- 'O' = enabled, 'D' = disabled
  f.prosecdef           as security_definer,
  f.proconfig           as function_settings -- should include search_path=""
from pg_trigger t
join pg_class tc      on tc.oid = t.tgrelid
join pg_namespace tn  on tn.oid = tc.relnamespace
join pg_proc f        on f.oid = t.tgfoid
join pg_namespace fn  on fn.oid = f.pronamespace
where not t.tgisinternal
  and tn.nspname = 'auth' and tc.relname = 'users'
  and f.proname = 'handle_new_user';
