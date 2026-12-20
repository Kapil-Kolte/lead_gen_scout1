# Scout — agentic app definition

## 1. Purpose
Scout finds and qualifies new clients for an AI automation agency, anywhere in the world. It combines two lead sources:
- **Demand**: people publicly asking right now for an automation, chatbot or AI agent to be built.
- **Fit**: businesses that match the agency's ideal client profile (ICP) and show signs of needing automation.

Every lead gets a 0–100 score from four checks. Every point of that score is backed by a stored proof link.

## 2. Inputs (the ICP profile)
Set in the app at `/settings/icp` and stored in `icp_profiles`:

| Field | Example |
|---|---|
| `offer` | "AI receptionist + WhatsApp booking bot for clinics, from $1,500 setup + $300/mo" |
| `services[]` | chatbot, voice agent, workflow automation, CRM integration |
| `industries[]` | dental clinics, med spas, real estate agencies |
| `countries[]` / `cities[]` | AE: Dubai, Abu Dhabi; GB: London |
| `min_budget_usd` | 1000 |
| `keywords[]` (Demand Watch) | "chatbot", "automate", "AI agent", "n8n", "Zapier", "WhatsApp bot" |
| `subreddits[]` | automation, smallbusiness, Entrepreneur, forhire, n8n |
| `languages[]` | en, ar |
| `caps` | max businesses per run: 50; max credits per run: per tool (see §8) |

A **mission** is one saved search (an ICP slice plus a schedule), for example "Dental clinics · Dubai · weekly".

## 3. Agents (missions)

Scout is a **workflow with agentic steps**: code controls the order, caps and storage, and Claude (`claude-opus-5-5`) makes the judgment calls. Only Enrich runs a true tool-use loop, because the next step depends on what it finds.

### 3.1 Demand Watch
- **Trigger:** cron every 2 h (`/api/cron/demand-watch`), plus a "Run now" button.
- **Tools:** Freelancer API, Reddit API, Claude.
- **Steps:**
  1. For each keyword, fetch active Freelancer projects and new Reddit posts from the last 7 days.
  2. Skip anything already in `demand_signals` (`source + external_id`).
  3. Send each new item to Claude (effort `low`) to classify it with the `DemandSignal` schema.
  4. Keep items where `is_request = true` and `match_score ≥ 60`.
  5. Upsert into `demand_signals`. If the poster names a business or website, create or link a `businesses` row (`origin='demand'`) and queue it for Enrich.
  6. Alert the owner immediately (Telegram) if `match_score ≥ 80` and budget ≥ `min_budget_usd`.
- **Output schema `DemandSignal`:**
  - `is_request: boolean`
  - `service: enum`
  - `summary: string (≤ 280)`
  - `budget_usd: number | null`
  - `urgency: low|med|high`
  - `country: string | null`
  - `business_name: string | null`
  - `website: string | null`
  - `match_score: 0–100`
  - `reason: string`
  - `source_url: string`: must equal the item's proof URL
- **Stop when:** all keywords are processed, or the cap of 200 items or 20 minutes is reached.

### 3.2 Prospect
- **Trigger:** cron per mission (default weekly), plus "Run now".
- **Tools:** SerpAPI (google_maps, then google), Claude.
- **Steps:**
  1. For each (industry × city), search Maps, up to 3 pages.
  2. Dedupe on `place_id` and drop results that are permanently closed.
  3. Send batches of 20 to Claude (effort `low`) for an ICP-fit check with the `ProspectFit` schema. This drops chains and franchises if the ICP says so, and wrong categories.
  4. Upsert into `businesses` with `status='new'` and queue them for Enrich.
- **Output schema `ProspectFit`:**
  - `place_id`
  - `fits: boolean`
  - `category_match: boolean`
  - `is_chain: boolean`
  - `reason`
- **Stop when:** the mission cap of businesses or credits is reached.

### 3.3 Enrich (tool-use agent)
- **Trigger:** queue worker (`/api/cron/enrich`, every 10 min, 10 businesses per call).
- **Tools given to Claude:**
  - `map_site(url)`
  - `scrape_page(url)`
  - `hunter_domain_search(domain)`
  - `hunter_email_finder(domain, first, last)`
  - `verify_email(email)`
  - `finish(result)`
- **Loop rules:**
  - Claude Tool Runner (`betaZodTool`, strict schemas, effort `medium`).
  - A maximum of 8 tool calls per business; the code enforces credit caps inside each tool.
  - Claude should look for the owner, founder, managing director, practice manager or clinic director.
  - Every name and email it returns must carry the URL where it was seen.
- **Output schema `EnrichResult`:**
  - `decision_maker: { name, role, source_url } | null`
  - `emails: [{ email, kind: personal|generic, found_via: hunter|website, source_url, confidence }]`
  - `phone: string | null`
  - `whatsapp: string | null`
  - `site_facts: [{ fact, source_url }]`: things like booking method, chat widget present, number of locations, pricing shown, hiring
- **After the loop (code):**
  1. ZeroBounce validates the chosen email; apply the status rules in `api-tests.md` §8.
  2. Upsert into `contacts`.
  3. Write `site_facts` as pending evidence.
  4. Set `businesses.status='enriched'`.
- **Stop when:** `finish` is called, or 8 calls are used, or the credit cap is reached. Then set `status='enrich_partial'`.

### 3.4 Assess
- **Trigger:** runs after Enrich for each business (queue), and after Demand Watch for demand-origin leads.
- **Tools:** Google PageSpeed (background), Claude (effort `medium`), stored evidence.
- **Steps:**
  1. Run PageSpeed on the website (mobile).
  2. Gather all evidence for the business: Maps data, site facts, demand signal, contact verification.
  3. Claude fills the `Assessment` schema. Each point awarded must reference an evidence item by id; the code rejects any point without a `source_url`.
  4. The code recomputes the totals: it never trusts Claude's arithmetic.
  5. Save to `assessments` and `evidence`, and set the tier.
  6. Notify the owner per §6.

## 4. Scoring rubric (0–25 each, total 0–100)

| Check | Points | Signal (each needs a proof URL) |
|---|---|---|
| **Fit** | 10 | Industry matches the ICP (Maps category or website) |
| | 5 | Located in a target city or country (Maps address) |
| | 5 | Size: 2 or more locations, or 5 or more staff listed (website or Maps) |
| | 5 | Not a chain or franchise when the ICP excludes them; offer-relevant services listed |
| **Need** | 10 | A public request for automation (Demand Watch signal), or a job post for receptionist/admin roles |
| | 5 | Mobile PageSpeed below 50 (PageSpeed report URL) |
| | 5 | No chat or booking automation: "call to book" or a contact form only (website page) |
| | 5 | Manual-process pain in reviews: "never answer the phone", slow replies (Maps reviews URL) |
| **Can pay** | 10 | Stated budget ≥ `min_budget_usd` (Freelancer/Reddit), or premium pricing on the website |
| | 5 | 100 or more Google reviews, or rating ≥ 4.5 with 50 or more reviews (Maps) |
| | 5 | Multiple locations or active hiring (website careers page) |
| | 5 | A paid tool stack is visible (online booking SaaS, CRM, ads pixel) on the website |
| **Reachable** | 8 | Decision maker identified by name and role (website or Hunter source) |
| | 7 | Email verified `valid` (catch-all = 3 points) |
| | 5 | Direct phone or WhatsApp is public (Maps or website) |
| | 5 | Website and contact page are live (Firecrawl source URL) |

Each check is capped at 25. **Tier:** Hot ≥ 75 · Warm 50–74 · Cold < 50. Points without a proof URL = 0.

## 5. Data model (Supabase, RLS on every table)
- `icp_profiles`: (owner_id, offer, services[], industries[], countries[], cities[], keywords[], subreddits[], min_budget_usd, caps jsonb)
- `missions`: (owner_id, icp_profile_id, name, type `demand_watch|prospect`, schedule, active)
- `mission_runs`: (mission_id, status `queued|running|done|failed`, started_at, finished_at, stats jsonb, error)
- `demand_signals`: (source `freelancer|reddit`, external_id, title, excerpt, url, budget_usd, posted_at, match_score, classification jsonb, business_id?)
- `businesses`: (place_id?, name, category, address, city, country, phone, website, domain, rating, reviews_count, origin `prospect|demand`, status `new|enriched|enrich_partial|assessed|archived`)
- `contacts`: (business_id, name, role, email, email_status, phone, whatsapp, source_url)
- `assessments`: (business_id, fit, need, can_pay, reachable, total, tier, summary, model, assessed_at)
- `evidence`: (assessment_id?, business_id, check, points, reason, source_url, snippet, captured_at)
- `api_usage`: (tool, endpoint, credits, tokens_in, tokens_out, mission_run_id, created_at)
- `notifications`: (channel `telegram|email|whatsapp`, business_id?, status `sent|failed|stubbed`, payload_summary, sent_at)

## 6. Notifications (owner only — never to leads)
| Event | Channel |
|---|---|
| Hot lead (≥ 75), or a demand signal ≥ 80 with budget ≥ min | Telegram immediately; WhatsApp if `ALERT_WHATSAPP_TO` is set (max 10 a day) |
| Daily summary (08:00 owner time) | Resend email digest: new hot and warm leads with proof links |
| Mission run failed | Telegram |

In `SCOUT_TEST_MODE=1` every channel writes `notifications.status='stubbed'` and sends nothing.

## 7. Orchestration
```
            ┌──────────────── cron / Run now ────────────────┐
            ▼                                                ▼
   Demand Watch (2h)                                 Prospect (weekly)
   Freelancer + Reddit → Claude classify             SerpAPI Maps → Claude fit
            │ demand_signals (+business)                     │ businesses(status=new)
            └───────────────┬────────────────────────────────┘
                            ▼
                Enrich queue (every 10 min, 10/batch)
          Claude tool loop: Firecrawl · Hunter · ZeroBounce
                            │ contacts + site_facts evidence
                            ▼
                Assess (PageSpeed bg + Claude rubric)
                            │ assessments + evidence (proof URLs)
                            ▼
           Dashboard  ·  Telegram / WhatsApp hot alerts  ·  Resend digest
```
- Queues are rows with a `status` column. Workers claim them with `update ... where status='new' ... returning` to stay idempotent.
- Each route handler finishes within the platform time limit by processing small batches.

## 8. Cost and rate guards (defaults; editable in `icp_profiles.caps`)
| Tool | Per mission run | Per day |
|---|---|---|
| SerpAPI | 30 searches | 100 |
| Firecrawl | 5 pages × 50 businesses | 1,000 pages |
| Hunter | 50 searches + 25 finders | plan limit |
| ZeroBounce | 50 validations | 200 |
| PageSpeed | 50 | 1,000 |
| Claude | 300 calls | budget alert at $10/day |
| Reddit / Freelancer | 60 / 60 req per min | — |

When a cap is hit: stop the step, mark the run `done` with `stats.capped=true`, and tell the owner in the summary.

## 9. UI
- `/`: lead list (tier badges, total, the 4 scores, source icons) with filters (tier, mission, country, source)
- `/leads/[id]`: lead card with the 4 checks; each point shows its reason and **proof link**; contacts with email status; demand signal
- `/missions`: create, edit and run missions; run history with credits used
- `/settings/icp`: the ICP form
- `/usage`: credits and tokens per tool per day

## 10. Out of scope
- automatic outreach to leads
- LinkedIn scraping
- bidding on or messaging Freelancer and Reddit users
- billing or multi-tenant SaaS
- mobile apps
- buying data
