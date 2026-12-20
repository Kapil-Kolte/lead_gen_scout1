-- Scout initial schema
-- Covers docs/agent-definition.md §5 and the CLAUDE.md decisions of 2026-12-20:
-- leads are businesses only, opportunities are stored separately, USD cost caps, the currency
-- table, alerts with feedback, approvals on drafts, and chat.
--
-- Rules applied to every table:
--  * owner_id uuid not null -> auth.users, default auth.uid()
--  * row level security on, with policies "to authenticated" using (select auth.uid()) = owner_id
--  * tables only the server writes (runs, assessments, evidence, alerts, api_usage) are read-only for users
--  * child rows reference (parent_id, owner_id), so a row can never point at another user's data
--  * service-role code bypasses RLS, so it must always set owner_id itself

-- ---------------------------------------------------------------------------
-- Shared types and helpers
-- ---------------------------------------------------------------------------

create domain public.currency_code as text
  check (value in ('USD', 'INR', 'EUR', 'GBP', 'AUD', 'CAD', 'AED', 'SGD'));

create domain public.http_url as text
  check (value ~* '^https?://[^\s]+$');

create domain public.usd_amount as numeric(12, 6)
  check (value >= 0);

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
-- user_settings: one row per user (created by trigger on signup)
-- ---------------------------------------------------------------------------

create table public.user_settings (
  owner_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  display_name text,
  daily_cost_cap_usd numeric(10, 2) not null default 2.00
    check (daily_cost_cap_usd >= 0 and daily_cost_cap_usd <= 1000),
  alert_threshold integer not null default 70
    check (alert_threshold between 0 and 100),
  alerts_enabled boolean not null default true,
  home_currency public.currency_code not null default 'USD',
  timezone text not null default 'UTC',
  telegram_chat_id text,
  alert_email text,
  whatsapp_to text check (whatsapp_to is null or whatsapp_to ~ '^\+[1-9][0-9]{6,14}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger user_settings_updated_at before update on public.user_settings
  for each row execute function public.set_updated_at();

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.user_settings (owner_id) values (new.id)
  on conflict (owner_id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- icp_profiles: what the agency sells and to whom
-- ---------------------------------------------------------------------------

create table public.icp_profiles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null default 'Default',
  offer text not null,
  services text[] not null default '{}',
  industries text[] not null default '{}',
  countries text[] not null default '{}',   -- ISO 3166-1 alpha-2, e.g. AE
  cities text[] not null default '{}',
  keywords text[] not null default '{}',
  languages text[] not null default '{en}',
  exclude_chains boolean not null default true,
  min_budget_amount numeric(12, 2) check (min_budget_amount is null or min_budget_amount >= 0),
  min_budget_currency public.currency_code,
  min_budget_usd_equivalent numeric(12, 2),
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, owner_id),
  constraint icp_budget_complete check (
    (min_budget_amount is null and min_budget_currency is null and min_budget_usd_equivalent is null)
    or (min_budget_amount is not null and min_budget_currency is not null and min_budget_usd_equivalent is not null)
  )
);

create unique index icp_profiles_one_default on public.icp_profiles (owner_id) where is_default;
create index icp_profiles_owner on public.icp_profiles (owner_id);
create trigger icp_profiles_updated_at before update on public.icp_profiles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- missions and mission_runs
-- ---------------------------------------------------------------------------

create table public.missions (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  icp_profile_id uuid not null,
  name text not null,
  type text not null check (type in ('demand_watch', 'prospect')),
  schedule text not null default 'manual',  -- 'manual' or a cron expression
  active boolean not null default true,
  last_run_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, owner_id),
  foreign key (icp_profile_id, owner_id) references public.icp_profiles (id, owner_id) on delete cascade
);

create index missions_owner on public.missions (owner_id);
create index missions_icp on public.missions (icp_profile_id);
create trigger missions_updated_at before update on public.missions
  for each row execute function public.set_updated_at();

create table public.mission_runs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  mission_id uuid,
  kind text not null check (kind in ('demand_watch', 'prospect', 'enrich', 'assess', 'draft', 'chat')),
  status text not null default 'queued' check (status in ('queued', 'running', 'done', 'capped', 'failed')),
  cost_cap_usd public.usd_amount not null,
  cost_usd public.usd_amount not null default 0,
  stats jsonb not null default '{}',
  error text,
  started_at timestamptz,
  finished_at timestamptz,
  created_at timestamptz not null default now(),
  unique (id, owner_id),
  foreign key (mission_id, owner_id) references public.missions (id, owner_id) on delete set null (mission_id)
);

create index mission_runs_owner_created on public.mission_runs (owner_id, created_at desc);
create index mission_runs_mission on public.mission_runs (mission_id);
create index mission_runs_status on public.mission_runs (status) where status in ('queued', 'running');

-- ---------------------------------------------------------------------------
-- leads: businesses only (decision 1)
-- ---------------------------------------------------------------------------

create table public.leads (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null,
  website public.http_url,
  domain text check (domain is null or domain ~ '^[a-z0-9.-]+\.[a-z]{2,}$'),
  country text check (country is null or country ~ '^[A-Z]{2}$'),
  city text,
  niche text,
  source text not null check (source in ('prospect', 'demand', 'manual', 'chat')),
  source_url public.http_url,
  phones text[] not null default '{}',
  emails text[] not null default '{}',
  linkedin_url public.http_url,          -- only links found in other sources; never scraped (decision 5)
  instagram_url public.http_url,
  founder_name text,
  founder_linkedin_url public.http_url,
  notes text,
  place_id text,                          -- SerpAPI / Google Maps id
  rating numeric(2, 1) check (rating is null or rating between 0 and 5),
  reviews_count integer check (reviews_count is null or reviews_count >= 0),
  status text not null default 'new'
    check (status in ('new', 'enriching', 'enriched', 'enrich_partial', 'assessed', 'archived')),
  score_total integer check (score_total is null or score_total between 0 and 100),
  tier text check (tier is null or tier in ('hot', 'warm', 'cold')),
  mission_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, owner_id),
  foreign key (mission_id, owner_id) references public.missions (id, owner_id) on delete set null (mission_id)
);

create unique index leads_owner_place on public.leads (owner_id, place_id) where place_id is not null;
create unique index leads_owner_domain on public.leads (owner_id, domain) where domain is not null;
create index leads_owner_created on public.leads (owner_id, created_at desc);
create index leads_owner_status on public.leads (owner_id, status);
create index leads_owner_score on public.leads (owner_id, score_total desc nulls last);
create index leads_mission on public.leads (mission_id);
create trigger leads_updated_at before update on public.leads
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- opportunities: job posts and public requests, kept apart from leads (decisions 1, 3, 5)
-- ---------------------------------------------------------------------------

create table public.opportunities (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  source text not null check (source in ('freelancer', 'reddit', 'web')),
  external_id text not null,
  kind text not null default 'request' check (kind in ('request', 'job_post')),
  title text not null,
  excerpt text check (excerpt is null or char_length(excerpt) <= 2000),
  url public.http_url not null,
  author text,
  posted_at timestamptz,
  budget_amount numeric(12, 2) check (budget_amount is null or budget_amount >= 0),
  budget_currency public.currency_code,
  budget_usd_equivalent numeric(12, 2),
  match_score integer check (match_score is null or match_score between 0 and 100),
  classification jsonb not null default '{}',
  status text not null default 'new' check (status in ('new', 'saved', 'dismissed', 'converted')),
  lead_id uuid,
  mission_run_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, owner_id),
  unique (owner_id, source, external_id),
  constraint opportunity_budget_complete check (
    (budget_amount is null and budget_currency is null and budget_usd_equivalent is null)
    or (budget_amount is not null and budget_currency is not null and budget_usd_equivalent is not null)
  ),
  foreign key (lead_id, owner_id) references public.leads (id, owner_id) on delete set null (lead_id),
  foreign key (mission_run_id, owner_id) references public.mission_runs (id, owner_id) on delete set null (mission_run_id)
);

create index opportunities_owner_created on public.opportunities (owner_id, created_at desc);
create index opportunities_owner_status on public.opportunities (owner_id, status);
create index opportunities_lead on public.opportunities (lead_id);
create index opportunities_run on public.opportunities (mission_run_id);
create trigger opportunities_updated_at before update on public.opportunities
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- contacts: people at a lead
-- ---------------------------------------------------------------------------

create table public.contacts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid not null,
  name text,
  role text,
  is_decision_maker boolean not null default false,
  email text check (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  email_status text not null default 'unverified' check (email_status in
    ('unverified', 'valid', 'catch-all', 'unknown', 'invalid', 'spamtrap', 'abuse', 'do_not_mail')),
  email_checked_at timestamptz,
  email_confidence integer check (email_confidence is null or email_confidence between 0 and 100),
  phone text,
  whatsapp text,
  linkedin_url public.http_url,
  source_url public.http_url not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, owner_id),
  foreign key (lead_id, owner_id) references public.leads (id, owner_id) on delete cascade
);

create unique index contacts_lead_email on public.contacts (lead_id, lower(email)) where email is not null;
create index contacts_lead on public.contacts (lead_id);
create index contacts_owner on public.contacts (owner_id);
create trigger contacts_updated_at before update on public.contacts
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- assessments and evidence (a proof URL for every point)
-- ---------------------------------------------------------------------------

create table public.assessments (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid not null,
  fit integer not null check (fit between 0 and 25),
  need integer not null check (need between 0 and 25),
  can_pay integer not null check (can_pay between 0 and 25),
  reachable integer not null check (reachable between 0 and 25),
  total integer generated always as (fit + need + can_pay + reachable) stored,
  -- Score bands from decision 4: Hot 70+ · Warm 40–69 · Cold < 40
  tier text generated always as (
    case
      when fit + need + can_pay + reachable >= 70 then 'hot'
      when fit + need + can_pay + reachable >= 40 then 'warm'
      else 'cold'
    end
  ) stored,
  summary text,
  model text,
  mission_run_id uuid,
  created_at timestamptz not null default now(),
  unique (id, owner_id),
  foreign key (lead_id, owner_id) references public.leads (id, owner_id) on delete cascade,
  foreign key (mission_run_id, owner_id) references public.mission_runs (id, owner_id) on delete set null (mission_run_id)
);

create index assessments_lead_created on public.assessments (lead_id, created_at desc);
create index assessments_owner_total on public.assessments (owner_id, total desc);
create index assessments_run on public.assessments (mission_run_id);

create table public.evidence (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid not null,
  assessment_id uuid,                      -- null = collected fact not yet used in a score
  category text not null check (category in ('fit', 'need', 'can_pay', 'reachable', 'fact')),
  points integer not null default 0 check (points between 0 and 25),
  reason text not null,
  source_url public.http_url not null,
  snippet text check (snippet is null or char_length(snippet) <= 1000),
  captured_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint evidence_points_need_assessment check (points = 0 or assessment_id is not null),
  constraint evidence_fact_has_no_points check (category <> 'fact' or points = 0),
  foreign key (lead_id, owner_id) references public.leads (id, owner_id) on delete cascade,
  foreign key (assessment_id, owner_id) references public.assessments (id, owner_id) on delete cascade
);

create index evidence_lead on public.evidence (lead_id);
create index evidence_assessment on public.evidence (assessment_id);
create index evidence_owner on public.evidence (owner_id);

-- ---------------------------------------------------------------------------
-- drafts: outreach drafts; approved only on the Approvals page (decision 7). A human sends.
-- ---------------------------------------------------------------------------

create table public.drafts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid not null,
  contact_id uuid,
  channel text not null check (channel in ('email', 'whatsapp', 'linkedin', 'other')),
  subject text,
  body text not null,
  status text not null default 'pending_approval'
    check (status in ('pending_approval', 'approved', 'rejected', 'sent')),
  reviewer_note text,
  decided_at timestamptz,
  sent_at timestamptz,                     -- set when the human marks it as sent
  mission_run_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (lead_id, owner_id) references public.leads (id, owner_id) on delete cascade,
  foreign key (contact_id, owner_id) references public.contacts (id, owner_id) on delete set null (contact_id),
  foreign key (mission_run_id, owner_id) references public.mission_runs (id, owner_id) on delete set null (mission_run_id)
);

create index drafts_owner_status on public.drafts (owner_id, status, created_at desc);
create index drafts_lead on public.drafts (lead_id);
create index drafts_contact on public.drafts (contact_id);
create index drafts_run on public.drafts (mission_run_id);
create trigger drafts_updated_at before update on public.drafts
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- alerts: owner notifications plus 👍/👎 feedback (decisions 4 and 7)
-- ---------------------------------------------------------------------------

create table public.alerts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  lead_id uuid,
  opportunity_id uuid,
  channel text not null check (channel in ('telegram', 'email', 'whatsapp')),
  status text not null check (status in ('sent', 'failed', 'stubbed', 'skipped')),
  skip_reason text check (skip_reason is null or skip_reason in
    ('below_threshold', 'daily_cap', 'duplicate', 'alerts_disabled', 'no_channel', 'rate_limited')),
  score integer check (score is null or score between 0 and 100),
  dedupe_key text not null,
  provider_message_id text,
  feedback text check (feedback is null or feedback in ('up', 'down')),
  feedback_at timestamptz,
  sent_at timestamptz,
  created_at timestamptz not null default now(),
  constraint alert_has_subject check (lead_id is not null or opportunity_id is not null),
  foreign key (lead_id, owner_id) references public.leads (id, owner_id) on delete cascade,
  foreign key (opportunity_id, owner_id) references public.opportunities (id, owner_id) on delete cascade
);

-- One real send per subject and channel. Skipped rows do not block a later send.
create unique index alerts_dedupe on public.alerts (owner_id, channel, dedupe_key)
  where status in ('sent', 'stubbed');
create index alerts_owner_created on public.alerts (owner_id, created_at desc);
create index alerts_lead on public.alerts (lead_id);
create index alerts_opportunity on public.alerts (opportunity_id);
create index alerts_provider_msg on public.alerts (channel, provider_message_id) where provider_message_id is not null;

-- ---------------------------------------------------------------------------
-- api_usage: every paid call, with cost in USD computed by code from logged usage (decision 2)
-- ---------------------------------------------------------------------------

create table public.api_usage (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  tool text not null,
  endpoint text,
  model text,
  credits numeric(12, 4) not null default 0 check (credits >= 0),
  tokens_in integer not null default 0 check (tokens_in >= 0),
  tokens_out integer not null default 0 check (tokens_out >= 0),
  cost_usd public.usd_amount not null default 0,
  mission_run_id uuid,
  lead_id uuid,
  created_at timestamptz not null default now(),
  foreign key (mission_run_id, owner_id) references public.mission_runs (id, owner_id) on delete set null (mission_run_id),
  foreign key (lead_id, owner_id) references public.leads (id, owner_id) on delete set null (lead_id)
);

create index api_usage_owner_created on public.api_usage (owner_id, created_at desc);
create index api_usage_run on public.api_usage (mission_run_id);
create index api_usage_lead on public.api_usage (lead_id);

-- Daily spend per user (UTC days). security_invoker makes RLS on api_usage apply.
create view public.daily_costs with (security_invoker = true) as
  select
    owner_id,
    (created_at at time zone 'utc')::date as day,
    sum(cost_usd)::numeric(12, 6) as cost_usd,
    count(*) as calls
  from public.api_usage
  group by owner_id, (created_at at time zone 'utc')::date;

-- ---------------------------------------------------------------------------
-- chat_messages
-- ---------------------------------------------------------------------------

create table public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  thread_id uuid not null,
  role text not null check (role in ('user', 'assistant')),
  content text not null,
  created_at timestamptz not null default now()
);

create index chat_messages_thread on public.chat_messages (owner_id, thread_id, created_at);

-- ---------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------

alter table public.user_settings  enable row level security;
alter table public.icp_profiles   enable row level security;
alter table public.missions       enable row level security;
alter table public.mission_runs   enable row level security;
alter table public.leads          enable row level security;
alter table public.opportunities  enable row level security;
alter table public.contacts       enable row level security;
alter table public.assessments    enable row level security;
alter table public.evidence       enable row level security;
alter table public.drafts         enable row level security;
alter table public.alerts         enable row level security;
alter table public.api_usage      enable row level security;
alter table public.chat_messages  enable row level security;

-- Users fully manage: settings (no insert/delete: one row from the trigger), ICPs, missions, leads, contacts, chat
create policy "own settings: select" on public.user_settings for select to authenticated
  using ((select auth.uid()) = owner_id);
create policy "own settings: update" on public.user_settings for update to authenticated
  using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id);

do $$
declare
  t text;
begin
  foreach t in array array['icp_profiles', 'missions', 'leads', 'contacts', 'chat_messages'] loop
    execute format('create policy "own rows: select" on public.%I for select to authenticated using ((select auth.uid()) = owner_id)', t);
    execute format('create policy "own rows: insert" on public.%I for insert to authenticated with check ((select auth.uid()) = owner_id)', t);
    execute format('create policy "own rows: update" on public.%I for update to authenticated using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id)', t);
    execute format('create policy "own rows: delete" on public.%I for delete to authenticated using ((select auth.uid()) = owner_id)', t);
  end loop;

  -- Written by the server only; users can read them (and delete opportunities and drafts)
  foreach t in array array['mission_runs', 'opportunities', 'assessments', 'evidence', 'drafts', 'alerts', 'api_usage'] loop
    execute format('create policy "own rows: select" on public.%I for select to authenticated using ((select auth.uid()) = owner_id)', t);
  end loop;

  foreach t in array array['opportunities', 'drafts'] loop
    execute format('create policy "own rows: update" on public.%I for update to authenticated using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id)', t);
    execute format('create policy "own rows: delete" on public.%I for delete to authenticated using ((select auth.uid()) = owner_id)', t);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- Grants: anon gets nothing; authenticated is limited by the policies above
-- ---------------------------------------------------------------------------

-- Supabase's default privileges grant everything to anon and authenticated; start from zero.
revoke all on all tables in schema public from anon, authenticated;

grant select, update on public.user_settings to authenticated;
grant select, insert, update, delete on
  public.icp_profiles, public.missions, public.leads, public.contacts, public.chat_messages
  to authenticated;
grant select, update, delete on public.opportunities, public.drafts to authenticated;
grant select on
  public.mission_runs, public.assessments, public.evidence, public.alerts, public.api_usage, public.daily_costs
  to authenticated;

grant all on all tables in schema public to service_role;
