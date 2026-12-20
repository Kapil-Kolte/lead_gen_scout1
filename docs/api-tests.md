# API tests and data rules

One section per external API Scout uses. Each section gives the endpoints Scout calls, auth, limits and cost, the fields we read, the **data rules** the code must follow, the pitfalls, and the smoke test in `scripts/test-apis.mjs`.

> **Status: drafted from public docs (Dec 2026).** Lines marked `- [ ] VERIFY` are assumptions. `/test-apis` ticks a line only when a live check proves it. Plan limits and prices change, so check your own dashboard and update this file when they differ.

Run all checks: `node scripts/test-apis.mjs` · one check: `--only hunter` · also send owner test messages: `--send`

---

## 1. Claude API (Anthropic)
- **Endpoint:** `POST /v1/messages` via `@anthropic-ai/sdk`. Smoke test: `GET /v1/models/claude-opus-5-5`, which spends no tokens.
- **Auth:** `ANTHROPIC_API_KEY` (or `ant auth login` locally).
- **Model:** `claude-opus-5-5`, with 1M context and up to 128K output. Price: $4 / $20 per million tokens (input / output).
- **Data rules:**
  - Structured output only, through `client.messages.parse({ ..., output_config: { format: zodOutputFormat(Schema), effort } })`. Read `parsed_output`; never `JSON.parse` the text.
  - Set `effort` explicitly. The default is `medium`. Use `low` for triage and classification, and `medium` or `high` for scoring and extraction.
  - Forced `tool_choice` (`any` / `tool`) returns 400 on this model. Use `auto` + `strict: true` tools.
  - Check `stop_reason` before reading output. `refusal` means: log it and skip the item. `max_tokens` means: retry with a higher limit.
  - No assistant prefill. Do not send `temperature`, `top_p` or `top_k`.
  - Log `usage.input_tokens` / `output_tokens` to `api_usage`.
  - Never put API keys or raw personal data you do not need into prompts.
- **Pitfalls:** long requests should stream (`.stream().finalMessage()`). Thinking cannot be disabled on this model; lower `effort` instead.
- [ ] VERIFY `models.retrieve("claude-opus-5-5")` succeeds with this key
- [ ] VERIFY the org rate limit (Console → Limits) covers about 200 classification calls/hour

## 2. Supabase
- **Endpoints:** Postgres via `@supabase/supabase-js` / `@supabase/ssr`. Smoke test: `GET /auth/v1/health`, plus `GET /rest/v1/missions?limit=1` with the service role.
- **Auth:** anon key (browser, RLS applies); service-role key (server only, bypasses RLS).
- **Data rules:**
  - RLS is enabled on every table, with owner policies `(select auth.uid()) = owner_id`.
  - Service-role code must set `owner_id` explicitly.
  - Upsert on natural keys (`place_id`, `source + external_id`, `business_id + lower(email)`).
  - PostgREST returns at most 1000 rows per request by default, so paginate with `.range()`.
- **Pitfalls:**
  - `NEXT_PUBLIC_` exposes a value to the browser, so it is only for the URL and the anon key.
  - Use `@supabase/ssr` cookies in route handlers and server components.
- [ ] VERIFY auth health returns 200
- [ ] VERIFY the `missions` table is reachable after Phase 1 migrations

## 3. SerpAPI (Prospect)
- **Endpoints:**
  - `GET https://serpapi.com/search.json?engine=google_maps&q=<category>&ll=@<lat>,<lng>,<zoom>z&type=search` for local businesses
  - `engine=google` for web signals
  - `GET /account.json` (free)
- **Auth:** `api_key` query parameter (`SERPAPI_API_KEY`).
- **Limits and cost:**
  - Each search costs 1 credit.
  - Identical searches within about 1 hour are served from cache for free (`no_cache=false`).
  - Monthly quota depends on the plan.
- **Fields:** `local_results[]`: `place_id`, `data_id`, `title`, `type`/`types`, `address`, `phone`, `website`, `rating`, `reviews`, `gps_coordinates`, `operating_hours`.
- **Data rules:**
  - Dedupe on `place_id`.
  - Paginate with `start=0,20,40`, at most 3 pages per query per run.
  - If `website` is missing, store null and lower Reachable. Never guess a domain.
  - Evidence URL is the Maps place URL `https://www.google.com/maps/place/?q=place_id:<place_id>`.
  - Resolve city → `ll` with Google Maps' own coordinates. Do not let Claude invent coordinates.
- **Pitfalls:**
  - `location` is not supported with `ll` for `google_maps`.
  - Some results have no `place_id`. Skip those.
- [ ] VERIFY `local_results` contains `place_id`, `website`, `reviews` for "dental clinic" in Dubai
- [ ] VERIFY a repeated identical search does not consume a credit (account `this_month_usage` unchanged)

## 4. Firecrawl (Enrich)
- **Endpoints:**
  - `POST https://api.firecrawl.dev/v2/scrape` `{url, formats:["markdown"], onlyMainContent:true}`
  - `POST /v2/map` `{url}` to list site URLs
- **Auth:** `Authorization: Bearer FIRECRAWL_API_KEY`.
- **Limits and cost:**
  - About 1 credit per scraped page and 1 per map call.
  - Concurrency is limited by plan.
- **Fields:** `data.markdown`, `data.metadata.{title,description,sourceURL,url,statusCode}`, `data.links`.
- **Data rules:**
  - At most 5 pages per business: the homepage, plus pages from `/map` whose path matches `about|team|our-doctors|staff|leadership|contact|services|pricing`.
  - Evidence URL is `metadata.sourceURL` (falling back to `url`).
  - Pass only the markdown to Claude, truncated per page at about 30k characters, keeping the head and contact sections.
  - Respect robots.txt (Firecrawl does). Never log in, and never scrape LinkedIn.
- **Pitfalls:**
  - JS-heavy sites can take 10 s or more, so set `timeout`.
  - v1 and v2 response shapes differ slightly. Pin v2.
- [ ] VERIFY a v2 scrape of example.com returns `markdown` + `metadata.sourceURL`
- [ ] VERIFY the credits charged per scrape and per map on your plan

## 5. Freelancer.com API (Demand Watch)
- **Endpoint:** `GET https://www.freelancer.com/api/projects/0.1/projects/active/`
  - `?query=<text>&limit=50&offset=0&full_description=true&job_details=true&compact=true`
  - optional `jobs[]=<job_id>` and `countries[]=<code>`
- **Auth:**
  - Public reads work without a token.
  - Header `freelancer-oauth-v1: FREELANCER_OAUTH_TOKEN` gives higher limits.
- **Limits:** not published. Stay at 1 request/second or less and 500 or fewer per day.
- **Fields:** `result.projects[]`:
  - `id`, `title`, `preview_description`, `description`
  - `budget.{minimum,maximum}`, `currency.code`
  - `time_submitted` (unix seconds)
  - `seo_url`, `jobs[].name`, `bid_stats.bid_count`
  - `owner_id`, `language`
- **Data rules:**
  - Proof URL is `https://www.freelancer.com/projects/<seo_url>`.
  - Keep only projects whose `time_submitted` falls in the last 7 days.
  - Map `budget` with `currency.code` to USD for Can pay.
  - Dedupe on `source='freelancer' + id`.
  - **Read-only:** never bid, message or follow.
- **Pitfalls:**
  - `description` appears only with `full_description=true`.
  - Budgets are in the project's currency, not USD.
- [ ] VERIFY query "chatbot automation" returns projects with `seo_url`, `budget`, `currency`
- [ ] VERIFY the token header is accepted (no 401)

## 6. Reddit API (Demand Watch, via the Reddit app credentials)
- **Endpoints:**
  - `POST https://www.reddit.com/api/v1/access_token` (`grant_type=client_credentials`, Basic auth)
  - `GET https://oauth.reddit.com/r/<sub>/search?q=<q>&restrict_sr=1&sort=new&t=week&limit=100`
- **Auth:**
  - Script app at reddit.com/prefs/apps: `REDDIT_CLIENT_ID`, `REDDIT_CLIENT_SECRET`.
  - `REDDIT_USER_AGENT` like `web:scout-leads:v0.1 (by /u/<your_username>)`.
- **Limits:** 100 queries/min per OAuth client. Scout uses 60 or fewer. Tokens expire after about 1 hour.
- **Fields:** `data.children[].data`: `id`, `title`, `selftext`, `permalink`, `subreddit`, `author`, `created_utc`, `score`, `num_comments`, `link_flair_text`.
- **Data rules:**
  - Proof URL is `https://www.reddit.com<permalink>`.
  - Subreddits to watch are configured per ICP (e.g. r/automation, r/smallbusiness, r/Entrepreneur, r/n8n, r/forhire, r/dentistry).
  - Keep `[Hiring]`/request posts. Claude classifies intent.
  - **Read-only:** never post, comment or DM.
  - Store only what is needed: title, a short excerpt, author and link.
- **Pitfalls:**
  - Missing or generic User-Agent causes 429/403.
  - Commercial use may need Reddit's approval. Read the Data API terms before going live.
- [ ] VERIFY a client-credentials token is issued
- [ ] VERIFY search returns posts with `permalink`
- [ ] VERIFY your use case is allowed under Reddit's Data API terms

## 7. Hunter (Enrich)
- **Endpoints:**
  - `GET https://api.hunter.io/v2/domain-search?domain=<d>&seniority=executive,senior&department=executive,management&limit=10`
  - `GET /v2/email-finder?domain=<d>&first_name=&last_name=`
  - `GET /v2/account` (free)
- **Auth:** `api_key` query parameter (`HUNTER_API_KEY`).
- **Limits and cost:**
  - Domain search costs 1 credit per 1–10 emails returned. Email finder costs 1 credit only when an email is found.
  - About 15 requests/s for search and 10 requests/s for the finder.
- **Fields:**
  - `data.emails[]`: `value`, `type` (personal/generic), `confidence`, `first_name`, `last_name`, `position`, `seniority`, `department`, `sources[].uri`
  - `data.pattern`, `data.organization`
- **Data rules:**
  - Ignore `confidence < 70`.
  - Prefer `type=personal` with an owner/manager position.
  - A generic address (info@) is a fallback contact, never a decision maker.
  - Evidence is the first `sources[].uri`, or the Hunter domain page if there are no sources.
  - Call email-finder only when Firecrawl or Claude found a named decision maker.
- **Pitfalls:**
  - Many small businesses outside the US/EU return 0 results. That is expected, not an error.
- [ ] VERIFY the account endpoint shows the plan and remaining searches
- [ ] VERIFY credit charges for domain-search vs email-finder on your plan

## 8. ZeroBounce (Enrich)
- **Endpoints:**
  - `GET https://api.zerobounce.net/v2/validate?api_key=&email=&ip_address=`
  - `GET /v2/getcredits` (free)
  - `POST https://bulkapi.zerobounce.net/v2/sendfile` for batches
- **Auth:** `api_key` query parameter (`ZEROBOUNCE_API_KEY`).
- **Cost:**
  - 1 credit per validation.
  - Sandbox addresses (`valid@example.com`, `invalid@example.com`, …) are free.
  - `unknown` results are not charged.
- **Fields:** `status`, `sub_status`, `free_email`, `did_you_mean`, `mx_found`, `domain_age_days`.
- **Data rules:**

  | status | Scout action |
  |---|---|
  | `valid` | deliverable. Full Reachable email points |
  | `catch-all` | risky. Partial points, flag it in the UI |
  | `unknown` | retry once after 24 h, otherwise treat as risky |
  | `invalid`, `spamtrap`, `abuse`, `do_not_mail` | drop the email and never show it as a contact route |

  - Evidence URL: ZeroBounce has no public result URL, so store the status, sub_status and timestamp, and use the Hunter or website source URL as the proof link with the snippet "ZeroBounce: valid (<date>)".
- **Pitfalls:**
  - `getcredits` returns `-1` for an invalid key.
  - `ip_address` must be present, even if empty.
- [ ] VERIFY a sandbox `valid@example.com` returns `status=valid` and no credit is used
- [ ] VERIFY whether `unknown` is charged on your plan

## 9. Google PageSpeed Insights (Assess)
- **Endpoint:** `GET https://www.googleapis.com/pagespeedonline/v5/runPagespeed?url=<site>&strategy=mobile&category=performance&key=`
- **Auth:** `key` query parameter (`GOOGLE_PAGESPEED_API_KEY`, from a Google Cloud project with the PageSpeed Insights API enabled).
- **Limits:** free. About 25,000 requests/day and 400 per 100 s per project. Each call takes 10–40 s.
- **Fields:**
  - `lighthouseResult.categories.performance.score` (0–1)
  - `lighthouseResult.audits['largest-contentful-paint'].displayValue`
  - `loadingExperience.overall_category`
- **Data rules:**
  - Score = `round(score × 100)`. Mobile below 50 is a Need signal (website pain).
  - Proof URL is `https://pagespeed.web.dev/analysis?url=<encodeURIComponent(site)>&form_factor=mobile`.
  - Run in the background with a 90 s timeout and do not retry more than once.
- **Pitfalls:**
  - Sites that block Lighthouse return `lighthouseResult.runtimeError`. Treat that as "unknown", never as 0.
- [ ] VERIFY a call returns a performance score for example.com
- [ ] VERIFY the daily quota shown in Google Cloud console

## 10. Telegram Bot API (owner alerts)
- **Endpoints:** `POST https://api.telegram.org/bot<TOKEN>/sendMessage` `{chat_id, text, parse_mode:"HTML", disable_web_page_preview:true}`; `GET /getMe`.
- **Auth:**
  - The token is in the URL path, so never log URLs.
  - Get `TELEGRAM_CHAT_ID` by messaging your bot, then calling `getUpdates`.
- **Limits:** about 1 message/s per chat, 30 messages/s overall, and 4096 characters per message.
- **Data rules:**
  - Escape `& < >` in all dynamic text.
  - One alert per hot lead (≥ 75), plus one daily summary.
  - Batch more than 10 alerts into one message.
  - Store each sent alert in `notifications`.
- [ ] VERIFY `getMe` returns the bot username
- [ ] VERIFY a `--send` test message arrives in your chat

## 11. Resend (owner email digest)
- **Endpoints:** `POST https://api.resend.com/emails` `{from, to, subject, html, text}`; `GET /domains`.
- **Auth:** `Authorization: Bearer RESEND_API_KEY`.
- **Limits:** about 2–5 requests/s. The free tier has a daily and monthly cap.
- **Data rules:**
  - `from` (`RESEND_FROM_EMAIL`) must be on a **verified** domain. Without one, `onboarding@resend.dev` can send only to your own account email.
  - Send only to `OWNER_EMAIL`, never to leads (out of scope).
  - Send one daily digest.
- **Pitfalls:** a "sending access" key cannot list domains. The smoke test reports this as a note, not a failure.
- [ ] VERIFY the sending domain shows `status=verified`
- [ ] VERIFY a `--send` test email arrives

## 12. Twilio WhatsApp (owner alerts for hot leads)
- **Endpoint:** `POST https://api.twilio.com/2010-04-01/Accounts/<SID>/Messages.json` (form: `From=whatsapp:+…`, `To=whatsapp:+…`, `Body` or `ContentSid`).
- **Auth:** Basic auth with `TWILIO_ACCOUNT_SID` / `TWILIO_AUTH_TOKEN`.
- **Data rules:**
  - Sandbox sender `whatsapp:+14155238886`. The recipient must first send "join <code>" to it.
  - Outside the 24-hour customer-service window, only approved templates (`ContentSid`) are delivered.
  - Use it only for hot leads (≥ 75), at most 10 per day, and only to `ALERT_WHATSAPP_TO`.
- **Pitfalls:**
  - Error 63016 means you are outside the 24-hour window and must use a template.
  - Both numbers need the `whatsapp:` prefix.
- [ ] VERIFY the account fetch returns `status=active`
- [ ] VERIFY a `--send` WhatsApp test arrives (sandbox joined)

---

## Verification log
| Date | Tool | Result | Notes |
|---|---|---|---|
| | | | |
