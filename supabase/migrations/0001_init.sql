-- Scout: initial schema (15 tables)
-- Sources: CLAUDE.md "Decisions" (2026-12-20) and docs/agent-definition.md.
--
-- Rules applied to every table:
--  * user_id uuid not null -> auth.users (on delete cascade), default auth.uid()
--  * created_at / updated_at timestamptz, updated_at maintained by set_updated_at()
--  * row level security on; every policy is "to authenticated" and checks (select auth.uid()) = user_id
--  * runs, run_steps, jobs, alerts: users may only read their own rows; only the service role writes
--  * child rows reference (parent_id, user_id), so a row can never point at another user's data
--    (foreign-key checks ignore RLS, so this is enforced by the key itself)
--  * money = <x>_amount + <x>_currency + <x>_usd_equivalent (Decision 3), all three set or all null
--  * service-role code bypasses RLS, so it must always set user_id itself

-- ---------------------------------------------------------------------------
-- Shared types and helpers
-- ---------------------------------------------------------------------------

create domain public.currency_code as text
  check (value in ('USD', 'INR', 'EUR', 'GBP', 'AUD', 'CAD', 'AED', 'SGD'));

create domain public.http_url as text
  check (value ~* '^https?://[^\s]+$');

create domain public.e164_phone as text
  check (value ~ '^\+[1-9][0-9]{6,14}$');

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- 1. profiles: one row per user, created by the signup trigger
-- ---------------------------------------------------------------------------

create table public.profiles (
  user_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  display_name text,
  email text,
  timezone text not null default 'UTC'
    check (('2000-01-01 00:00:00+00'::timestamptz at time zone timezone) is not null), -- rejects unknown zones
  base_currency public.currency_code not null default 'USD',

  -- What the agency sells and to whom (agent-definition §2)
  offer text,
  services text[] not null default '{}',
  industries text[] not null default '{}',
  countries text[] not null default '{}',          -- ISO 3166-1 alpha-2, e.g. AE
  cities text[] not null default '{}',
  keywords text[] not null default '{}',
  subreddits text[] not null default '{}',
  languages text[] not null default '{en}',
  excluded_chains boolean not null default true,
  min_budget_amount numeric(14, 2) check (min_budget_amount is null or min_budget_amount >= 0),
  min_budget_currency public.currency_code,
  min_budget_usd_equivalent numeric(14, 2) check (min_budget_usd_equivalent is null or min_budget_usd_equivalent >= 0),

  -- Cost and alert rules (Decisions 2 and 4)
  daily_cost_cap_usd numeric(10, 2) not null default 2.00
    check (daily_cost_cap_usd between 0 and 1000),
  alert_threshold integer not null default 70 check (alert_threshold between 0 and 100),

  -- Owner alert channels
  telegram_enabled boolean not null default false,
  telegram_chat_id text,
  email_digest_enabled boolean not null default false,
  digest_email text check (digest_email is null or digest_email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  digest_hour integer not null default 8 check (digest_hour between 0 and 23),
  whatsapp_enabled boolean not null default false,
  whatsapp_to public.e164_phone,

  -- Per-tool limits (agent-definition §8) and saved searches
  caps jsonb not null default '{
    "max_businesses_per_run": 50,
    "serpapi":    {"per_run": 30,  "per_day": 100},
    "firecrawl":  {"per_run": 250, "per_day": 1000},
    "hunter":     {"searches_per_run": 50, "finders_per_run": 25},
    "zerobounce": {"per_run": 50,  "per_day": 200},
    "pagespeed":  {"per_run": 50,  "per_day": 1000},
    "claude":     {"calls_per_run": 300}
  }'::jsonb check (jsonb_typeof(caps) = 'object'),
  missions jsonb not null default '[]'::jsonb check (jsonb_typeof(missions) = 'array'),
    -- each item: {name, type: demand_watch|prospect, industries[], cities[], schedule, active}

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_min_budget_complete check (
    num_nulls(min_budget_amount, min_budget_currency, min_budget_usd_equivalent) in (0, 3)
  )
);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (user_id, email, display_name)
  values (new.id, new.email, new.raw_user_meta_data ->> 'full_name')
  on conflict (user_id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- 12. runs: one agent run (created first: many tables point at it)
-- ---------------------------------------------------------------------------

create table public.runs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  mission text not null check (mission in ('demand_watch', 'prospect', 'enrich', 'assess', 'draft', 'chat', 'digest')),
  trigger text not null default 'cron' check (trigger in ('cron', 'manual', 'chat')),
  status text not null default 'queued' check (status in ('queued', 'running', 'done', 'failed')),
  capped boolean not null default false,
  cost_cap_amount numeric(14, 6) check (cost_cap_amount is null or cost_cap_amount >= 0),
  cost_cap_currency public.currency_code,
  cost_cap_usd_equivalent numeric(14, 6) check (cost_cap_usd_equivalent is null or cost_cap_usd_equivalent >= 0),
  cost_amount numeric(14, 6) not null default 0 check (cost_amount >= 0),
  cost_currency public.currency_code not null default 'USD',
  cost_usd_equivalent numeric(14, 6) not null default 0 check (cost_usd_equivalent >= 0),
  stats jsonb not null default '{}'::jsonb,
  error text,
  started_at timestamptz,
  finished_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  constraint runs_cost_cap_complete check (
    num_nulls(cost_cap_amount, cost_cap_currency, cost_cap_usd_equivalent) in (0, 3)
  )
);

create index runs_user_created on public.runs (user_id, created_at desc);
create index runs_active on public.runs (status) where status in ('queued', 'running');

-- ---------------------------------------------------------------------------
-- 3. leads: businesses only (Decision 1)
-- ---------------------------------------------------------------------------

create table public.leads (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  -- LeadInput fields (Decision 1)
  name text not null,
  website public.http_url,
  domain text check (domain is null or (domain ~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' and domain !~ '^www\.')),
  country text check (country is null or country ~ '^[A-Z]{2}$'),
  city text,
  niche text,
  source text not null check (source in ('prospect', 'demand', 'manual')),
  source_url public.http_url,
  phones text[] not null default '{}',
  emails text[] not null default '{}',
  linkedin_url public.http_url,           -- only links found in other sources; never scraped (Decision 5)
  instagram_url public.http_url,
  founder_name text,
  founder_linkedin_url public.http_url,
  notes text,
  -- Google Maps data (SerpAPI)
  place_id text,
  category text,
  address text,
  rating numeric(2, 1) check (rating is null or rating between 0 and 5),
  reviews_count integer check (reviews_count is null or reviews_count >= 0),
  -- Pipeline state; score_total and tier are copied by code from the latest scores row
  status text not null default 'new'
    check (status in ('new', 'enriched', 'enrich_partial', 'assessed', 'archived')),
  score_total integer check (score_total is null or score_total between 0 and 100),
  tier text check (tier is null or tier in ('hot', 'warm', 'cold')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  constraint leads_user_domain unique (user_id, domain)
);

-- Leads with no website have no domain: dedupe those on the Maps place_id instead
create unique index leads_user_place_no_domain on public.leads (user_id, place_id)
  where domain is null and place_id is not null;
create index leads_user_created on public.leads (user_id, created_at desc);
create index leads_user_status on public.leads (user_id, status);
create index leads_user_score on public.leads (user_id, score_total desc nulls last);

-- ---------------------------------------------------------------------------
-- 2. opportunities: job posts and public requests, kept apart from leads (Decision 1)
-- ---------------------------------------------------------------------------

create table public.opportunities (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  source text not null check (source in ('freelancer', 'reddit')),
  external_id text not null,
  url public.http_url not null,            -- proof URL
  title text not null,
  excerpt text check (excerpt is null or char_length(excerpt) <= 2000),
  posted_at timestamptz,
  -- DemandSignal classification
  service text,
  summary text check (summary is null or char_length(summary) <= 280),
  urgency text check (urgency is null or urgency in ('low', 'med', 'high')),
  country text check (country is null or country ~ '^[A-Z]{2}$'),
  business_name text,
  website public.http_url,
  match_score integer check (match_score is null or match_score between 0 and 100),
  reason text,
  budget_amount numeric(14, 2) check (budget_amount is null or budget_amount >= 0),
  budget_currency public.currency_code,
  budget_usd_equivalent numeric(14, 2) check (budget_usd_equivalent is null or budget_usd_equivalent >= 0),
  classification jsonb not null default '{}'::jsonb,
  status text not null default 'new' check (status in ('new', 'reviewing', 'dismissed', 'converted')),
  lead_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  constraint opportunities_user_source_external unique (user_id, source, external_id),
  constraint opportunities_budget_complete check (
    num_nulls(budget_amount, budget_currency, budget_usd_equivalent) in (0, 3)
  ),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete set null (lead_id)
);

create index opportunities_user_created on public.opportunities (user_id, created_at desc);
create index opportunities_user_status on public.opportunities (user_id, status);
create index opportunities_lead on public.opportunities (lead_id);

-- ---------------------------------------------------------------------------
-- 4. contacts: people at a lead
-- ---------------------------------------------------------------------------

create table public.contacts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid not null,
  name text,
  role text,
  email text check (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  email_kind text check (email_kind is null or email_kind in ('personal', 'generic')),
  found_via text check (found_via is null or found_via in ('hunter', 'website')),
  confidence integer check (confidence is null or confidence between 0 and 100),
  email_status text not null default 'unverified'
    check (email_status in ('unverified', 'valid', 'catch_all', 'invalid', 'unknown', 'do_not_mail')),
  verified_at timestamptz,
  phone text,
  whatsapp text,
  linkedin_url public.http_url,
  source_url public.http_url not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete cascade
);

create unique index contacts_lead_email on public.contacts (lead_id, lower(email)) where email is not null;
create index contacts_lead on public.contacts (lead_id);
create index contacts_user on public.contacts (user_id);

-- ---------------------------------------------------------------------------
-- 5. signals: proof facts collected before scoring (the evidence pool)
-- ---------------------------------------------------------------------------

create table public.signals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid not null,
  opportunity_id uuid,
  kind text not null check (kind in
    ('maps', 'site_fact', 'pagespeed', 'demand', 'email_check', 'hiring', 'reviews', 'tech_stack')),
  fact text not null,
  value jsonb,
  source_url public.http_url not null,
  snippet text check (snippet is null or char_length(snippet) <= 1000),
  captured_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete cascade,
  foreign key (opportunity_id, user_id) references public.opportunities (id, user_id) on delete set null (opportunity_id)
);

create index signals_lead on public.signals (lead_id);
create index signals_opportunity on public.signals (opportunity_id);
create index signals_user on public.signals (user_id);

-- ---------------------------------------------------------------------------
-- 6. scores: one assessment of a lead; every awarded point carries a proof URL (rule 6)
-- ---------------------------------------------------------------------------

create table public.scores (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid not null,
  run_id uuid,
  fit integer not null check (fit between 0 and 25),
  need integer not null check (need between 0 and 25),
  can_pay integer not null check (can_pay between 0 and 25),
  reachable integer not null check (reachable between 0 and 25),
  total integer generated always as (fit + need + can_pay + reachable) stored,
  -- Score bands (Decision 4): Hot 70+ · Warm 40–69 · Cold < 40
  tier text generated always as (
    case
      when fit + need + can_pay + reachable >= 70 then 'hot'
      when fit + need + can_pay + reachable >= 40 then 'warm'
      else 'cold'
    end
  ) stored,
  -- [{check: fit|need|can_pay|reachable, points, reason, signal_id, source_url}]
  evidence jsonb not null default '[]'::jsonb,
  summary text,
  model text,
  assessed_at timestamptz not null default now(),
  cost_amount numeric(14, 6) check (cost_amount is null or cost_amount >= 0),
  cost_currency public.currency_code,
  cost_usd_equivalent numeric(14, 6) check (cost_usd_equivalent is null or cost_usd_equivalent >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  constraint scores_evidence_is_array check (jsonb_typeof(evidence) = 'array'),
  -- No proof URL, no point: every entry needs an http(s) source_url
  constraint scores_evidence_has_proof check (
    not jsonb_path_exists(evidence, '$[*] ? (!exists(@.source_url ? (@.type() == "string" && @ like_regex "^https?://")))')
  ),
  constraint scores_cost_complete check (
    num_nulls(cost_amount, cost_currency, cost_usd_equivalent) in (0, 3)
  ),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete cascade,
  foreign key (run_id, user_id) references public.runs (id, user_id) on delete set null (run_id)
);

create index scores_lead_assessed on public.scores (lead_id, assessed_at desc);
create index scores_user_total on public.scores (user_id, total desc);
create index scores_run on public.scores (run_id);

-- ---------------------------------------------------------------------------
-- 7. drafts: outreach drafts. Scout drafts; a human sends (approval on the Approvals page, Decision 7)
-- ---------------------------------------------------------------------------

create table public.drafts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid not null,
  contact_id uuid,
  opportunity_id uuid,
  run_id uuid,
  channel text not null check (channel in ('email', 'whatsapp', 'other')),
  subject text,
  body text not null,
  status text not null default 'draft' check (status in ('draft', 'approved', 'rejected', 'sent_manually')),
  approved_at timestamptz,
  model text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete cascade,
  foreign key (contact_id, user_id) references public.contacts (id, user_id) on delete set null (contact_id),
  foreign key (opportunity_id, user_id) references public.opportunities (id, user_id) on delete set null (opportunity_id),
  foreign key (run_id, user_id) references public.runs (id, user_id) on delete set null (run_id)
);

create index drafts_user_status on public.drafts (user_id, status, created_at desc);
create index drafts_lead on public.drafts (lead_id);
create index drafts_contact on public.drafts (contact_id);
create index drafts_opportunity on public.drafts (opportunity_id);
create index drafts_run on public.drafts (run_id);

-- ---------------------------------------------------------------------------
-- 9. alerts: owner notifications; send_alert checks threshold, daily cap and duplicates (Decision 4)
-- ---------------------------------------------------------------------------

create table public.alerts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid,
  opportunity_id uuid,
  channel text not null check (channel in ('telegram', 'email', 'whatsapp')),
  kind text not null check (kind in ('hot_lead', 'demand', 'run_failed', 'digest')),
  status text not null check (status in ('sent', 'failed', 'stubbed', 'skipped')),
  skip_reason text check (skip_reason is null or skip_reason in ('below_threshold', 'daily_cap', 'duplicate')),
  dedupe_key text not null,
  payload_summary text check (payload_summary is null or char_length(payload_summary) <= 4096),
  provider_message_id text,
  sent_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id),
  constraint alerts_skip_reason_only_when_skipped check ((status = 'skipped') = (skip_reason is not null)),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete cascade,
  foreign key (opportunity_id, user_id) references public.opportunities (id, user_id) on delete cascade
);

-- One real send per channel and dedupe key; skipped or failed rows do not block a later send
create unique index alerts_user_dedupe on public.alerts (user_id, channel, dedupe_key)
  where status in ('sent', 'stubbed');
create index alerts_user_created on public.alerts (user_id, created_at desc);
create index alerts_lead on public.alerts (lead_id);
create index alerts_opportunity on public.alerts (opportunity_id);
create index alerts_provider_msg on public.alerts (channel, provider_message_id) where provider_message_id is not null;

-- ---------------------------------------------------------------------------
-- 8. feedback: 👍 / 👎 from Telegram or the web, on exactly one target
-- ---------------------------------------------------------------------------

create table public.feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  rating text not null check (rating in ('up', 'down')),
  channel text not null check (channel in ('telegram', 'web')),
  comment text check (comment is null or char_length(comment) <= 2000),
  lead_id uuid,
  opportunity_id uuid,
  draft_id uuid,
  alert_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint feedback_one_target check (num_nonnulls(lead_id, opportunity_id, draft_id, alert_id) = 1),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete cascade,
  foreign key (opportunity_id, user_id) references public.opportunities (id, user_id) on delete cascade,
  foreign key (draft_id, user_id) references public.drafts (id, user_id) on delete cascade,
  foreign key (alert_id, user_id) references public.alerts (id, user_id) on delete cascade
);

create index feedback_user_created on public.feedback (user_id, created_at desc);
create index feedback_lead on public.feedback (lead_id);
create index feedback_opportunity on public.feedback (opportunity_id);
create index feedback_draft on public.feedback (draft_id);
create index feedback_alert on public.feedback (alert_id);

-- ---------------------------------------------------------------------------
-- 10. do_not_contact: suppression list
-- ---------------------------------------------------------------------------

create table public.do_not_contact (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null check (kind in ('domain', 'email', 'phone')),
  value text not null,
  reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint do_not_contact_normalized check (
    (kind = 'phone' and value ~ '^\+[1-9][0-9]{6,14}$')
    or (kind in ('domain', 'email') and value = lower(btrim(value)) and value <> '')
  ),
  constraint do_not_contact_user_kind_value unique (user_id, kind, value)
);

-- ---------------------------------------------------------------------------
-- 11. seen_items: items already processed, so the next run skips them
-- ---------------------------------------------------------------------------

create table public.seen_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  source text not null check (source ~ '^[a-z][a-z0-9_]*$'),   -- freelancer, reddit, maps, ...
  external_id text not null,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  outcome text not null default 'kept' check (outcome in ('kept', 'skipped', 'error')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint seen_items_user_source_external unique (user_id, source, external_id)
);

-- ---------------------------------------------------------------------------
-- 13. run_steps: every tool or paid call inside a run (the usage log, rule 8)
-- ---------------------------------------------------------------------------

create table public.run_steps (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  run_id uuid not null,
  seq integer not null check (seq >= 0),
  tool text not null,
  endpoint text,
  status text not null default 'ok' check (status in ('ok', 'error', 'capped', 'stubbed')),
  credits numeric(12, 4) not null default 0 check (credits >= 0),
  tokens_in integer not null default 0 check (tokens_in >= 0),
  tokens_out integer not null default 0 check (tokens_out >= 0),
  cache_read_tokens integer not null default 0 check (cache_read_tokens >= 0),
  cost_amount numeric(14, 6) not null default 0 check (cost_amount >= 0),
  cost_currency public.currency_code not null default 'USD',
  cost_usd_equivalent numeric(14, 6) not null default 0 check (cost_usd_equivalent >= 0),
  duration_ms integer check (duration_ms is null or duration_ms >= 0),
  error text,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint run_steps_run_seq unique (run_id, seq),
  foreign key (run_id, user_id) references public.runs (id, user_id) on delete cascade
);

create index run_steps_user_started on public.run_steps (user_id, started_at desc);

-- Spend for one user on one day, in that user's profile time zone. Runs as the caller,
-- so RLS limits a signed-in user to their own total; the service role can check anyone.
create or replace function public.daily_cost_usd(p_user uuid, p_day date default null)
returns numeric
language sql
stable
security invoker
set search_path = ''
as $$
  with tz as (
    select coalesce((select p.timezone from public.profiles p where p.user_id = p_user), 'UTC') as name
  ),
  bounds as (
    select
      coalesce(p_day, (now() at time zone tz.name)::date) as day,
      tz.name
    from tz
  )
  select coalesce(sum(s.cost_usd_equivalent), 0)::numeric(14, 6)
  from public.run_steps s, bounds b
  where s.user_id = p_user
    and s.started_at >= (b.day::timestamp at time zone b.name)
    and s.started_at <  ((b.day + 1)::timestamp at time zone b.name);
$$;

-- ---------------------------------------------------------------------------
-- 14. jobs: the work queue (enrich, assess, pagespeed, ...)
-- ---------------------------------------------------------------------------

create table public.jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null check (kind in ('enrich', 'assess', 'pagespeed', 'draft', 'alert', 'digest')),
  lead_id uuid,
  run_id uuid,
  status text not null default 'queued' check (status in ('queued', 'running', 'done', 'failed')),
  payload jsonb not null default '{}'::jsonb,
  attempts integer not null default 0 check (attempts >= 0),
  max_attempts integer not null default 3 check (max_attempts between 1 and 20),
  run_after timestamptz not null default now(),
  locked_at timestamptz,
  last_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete cascade,
  foreign key (run_id, user_id) references public.runs (id, user_id) on delete set null (run_id)
);

create index jobs_claim on public.jobs (kind, run_after) where status = 'queued';
create unique index jobs_one_active_per_lead on public.jobs (user_id, kind, lead_id)
  where status in ('queued', 'running') and lead_id is not null;
create index jobs_user_created on public.jobs (user_id, created_at desc);
create index jobs_lead on public.jobs (lead_id);
create index jobs_run on public.jobs (run_id);

-- ---------------------------------------------------------------------------
-- 15. review_items: the Approvals page queue
-- ---------------------------------------------------------------------------

create table public.review_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null check (kind in ('draft_approval', 'lead_review', 'opportunity_review')),
  lead_id uuid,
  draft_id uuid,
  opportunity_id uuid,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'dismissed')),
  decided_at timestamptz,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint review_items_target_matches_kind check (
    (kind = 'draft_approval' and draft_id is not null)
    or (kind = 'lead_review' and lead_id is not null)
    or (kind = 'opportunity_review' and opportunity_id is not null)
  ),
  foreign key (lead_id, user_id) references public.leads (id, user_id) on delete cascade,
  foreign key (draft_id, user_id) references public.drafts (id, user_id) on delete cascade,
  foreign key (opportunity_id, user_id) references public.opportunities (id, user_id) on delete cascade
);

-- One pending item per target
create unique index review_items_one_pending on public.review_items
  (user_id, kind, coalesce(draft_id, lead_id, opportunity_id)) where status = 'pending';
create index review_items_user_status on public.review_items (user_id, status, created_at desc);
create index review_items_lead on public.review_items (lead_id);
create index review_items_draft on public.review_items (draft_id);
create index review_items_opportunity on public.review_items (opportunity_id);

-- ---------------------------------------------------------------------------
-- updated_at triggers, row level security, policies
-- ---------------------------------------------------------------------------

do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles', 'opportunities', 'leads', 'contacts', 'signals', 'scores', 'drafts', 'feedback',
    'alerts', 'do_not_contact', 'seen_items', 'runs', 'run_steps', 'jobs', 'review_items'
  ] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.set_updated_at()',
                   t || '_updated_at', t);
    execute format('alter table public.%I enable row level security', t);
  end loop;

  -- Owner: read and write own rows
  foreach t in array array[
    'opportunities', 'leads', 'contacts', 'signals', 'scores', 'drafts', 'feedback',
    'do_not_contact', 'seen_items', 'review_items'
  ] loop
    execute format('create policy "own rows: select" on public.%I for select to authenticated using ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: insert" on public.%I for insert to authenticated with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: update" on public.%I for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "own rows: delete" on public.%I for delete to authenticated using ((select auth.uid()) = user_id)', t);
  end loop;

  -- Owner: read only (written by the service role)
  foreach t in array array['runs', 'run_steps', 'jobs', 'alerts'] loop
    execute format('create policy "own rows: select" on public.%I for select to authenticated using ((select auth.uid()) = user_id)', t);
  end loop;
end;
$$;

-- profiles: read and update own row; rows are created by the signup trigger, deleted by the auth cascade
create policy "own profile: select" on public.profiles for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "own profile: update" on public.profiles for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Grants: anon gets nothing; authenticated is limited by the policies above
-- ---------------------------------------------------------------------------

-- Supabase's default privileges grant everything to anon and authenticated; start from zero.
revoke all on all tables in schema public from anon, authenticated;

grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on
  public.opportunities, public.leads, public.contacts, public.signals, public.scores, public.drafts,
  public.feedback, public.do_not_contact, public.seen_items, public.review_items
  to authenticated;
grant select on public.runs, public.run_steps, public.jobs, public.alerts to authenticated;

grant all on all tables in schema public to service_role;

revoke execute on function public.daily_cost_usd(uuid, date) from public, anon;
grant execute on function public.daily_cost_usd(uuid, date) to authenticated, service_role;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
