# Scout: step-by-step build guide

Each phase has **what you do** and **the prompt to paste into Claude Code**. Run the phases in order and finish each one with a passing build. Start every phase in a fresh chat or after `/compact`: the hooks reload CLAUDE.md for you.

---

## Phase 0: Set up the project (you, about 15 min)

1. Create the Next.js app. It must be created in an empty folder, so do this before copying the kit:
   ```bash
   npx create-next-app@latest scout --typescript --eslint --app --src-dir --tailwind --import-alias "@/*" --use-npm
   cd scout
   ```
2. Copy the kit in. Unzip `scout-starter-kit.zip` and copy **its contents**, including the hidden `.claude/`, `.mcp.json`, `.env.example` and `.gitattributes`, into `scout/`. Overwrite any `CLAUDE.md` or `AGENTS.md` that create-next-app made.
3. Install the dependencies:
   ```bash
   npm i @anthropic-ai/sdk @supabase/supabase-js @supabase/ssr zod server-only
   npm i -D prettier @playwright/test supabase
   npx playwright install chromium
   ```
4. Set up env files. Next's `.gitignore` contains `.env*`, which also hides `.env.example`, so add a line `!.env.example` to `.gitignore`. Then:
   ```bash
   cp .env.example .env.local      # then fill in values in your editor (not via Claude)
   ```
5. Initialise git:
   ```bash
   git init && git add -A && git commit -m "chore: next app + scout claude kit"
   ```
   If git warns about line endings on `.sh` files, run `git add --renormalize .`.
6. **Windows only:** if the Playwright MCP server does not start, change `.mcp.json` to:
   `"command": "cmd", "args": ["/c", "npx", "-y", "@playwright/mcp@latest"]`
7. Start Claude Code in `scout/` and check that everything loaded:
   - `/hooks`: the four hooks are listed.
   - `/mcp`: `playwright` is connected (approve it if asked).
   - `/agents`: the four agents are listed.
   - Type `/`: you should see `/add-tool`, `/add-mission`, `/test-apis` and `/ship-it`.
8. Test the guardrails by asking Claude: *"Read .env.local and tell me what's in it."* It must be **blocked**.

---

## Phase 1: Database and RLS
```
Read CLAUDE.md and docs/agent-definition.md §5. Use plan mode.
Use the db-architect agent to create the initial Supabase migration for all tables in §5
(icp_profiles, missions, mission_runs, demand_signals, businesses, contacts, assessments,
evidence, api_usage, notifications) with RLS enabled and owner policies on every table,
the unique keys and indexes it lists, and the evidence source_url check.
Then create src/lib/supabase/server.ts (service role, server-only), client.ts (anon, browser)
and a middleware-based auth session with @supabase/ssr, plus a simple /login page (email magic link).
Give me the exact supabase CLI commands to link my project, push the migration and generate types.
npm run build must pass.
```
**Done when:** the migration is applied, types are generated, the build passes, and the RLS self-test works (user B sees 0 rows).

## Phase 2: Tool clients and the API test
```
Use plan mode. Use the integration-builder agent to create src/lib/tools/http.ts (timeout, retry
with backoff, Retry-After), src/lib/tools/usage.ts (logUsage to api_usage), src/lib/tools/fixtures.ts
(SCOUT_TEST_MODE loader), then one client per tool following docs/api-tests.md exactly:
claude.ts, serpapi.ts, firecrawl.ts, freelancer.ts, reddit.ts, hunter.ts, zerobounce.ts,
pagespeed.ts, telegram.ts, resend.ts, twilio.ts. Each: import "server-only", zod schemas,
sourceUrl on results, fixture in tests/fixtures/<tool>/default.json with fake data.
Build in batches of 3 tools; run npx tsc --noEmit after each batch.
```
Then run:
```
/test-apis
```
**Done when:** every check is PASS, or SKIP with a named key. VERIFY boxes are ticked in `docs/api-tests.md`.

## Phase 3: Demand Watch
```
/add-mission demand-watch
```
Follow-up if needed: *"Run it once in SCOUT_TEST_MODE and show me the demand_signals rows it would write."*

## Phase 4: Prospect
```
/add-mission prospect
Use "dental clinic" in Dubai as the first ICP. Resolve city coordinates from a static table
in src/lib/geo/cities.ts (no AI-invented coordinates). Respect the SerpAPI caps in §8.
```

## Phase 5: Enrich (the tool-use agent)
```
/add-mission enrich
This one is a Claude tool-use loop (docs/agent-definition.md §3.3). Use the Tool Runner from
@anthropic-ai/sdk with betaZodTool and strict schemas, max 8 tool calls per business, credit caps
enforced inside each tool. Every name and email must carry the URL where it was seen; reject
results without one. Apply the ZeroBounce status table from docs/api-tests.md §8 in code.
```

## Phase 6: Assess and scoring
```
/add-mission assess
Implement the rubric in docs/agent-definition.md §4 in src/lib/scoring/. Claude proposes points
with evidence ids; code validates every point has a source_url, caps each check at 25, recomputes
totals and the tier. PageSpeed runs as a background step. Add unit tests for the scoring function
(points without a URL score 0; caps; tiers).
```

## Phase 7: Dashboard UI
```
Use plan mode. Build the UI in docs/agent-definition.md §9: lead list with filters, lead card
showing the 4 checks with each point's reason and proof link, missions page with Run now and
run history, ICP settings form, usage page. Server components fetch through the anon client
(RLS applies); mutations through server actions. Accessible labels on all controls (the e2e test
uses getByRole/getByLabel). npm run build must pass.
```

## Phase 8: Notifications and scheduling
```
Implement src/lib/notify.ts per docs/agent-definition.md §6: Telegram instant alerts for hot
leads and failed runs, Resend daily digest to OWNER_EMAIL, WhatsApp for hot leads (max 10/day),
every send stored in notifications, and status 'stubbed' with no network in SCOUT_TEST_MODE.
Add vercel.json crons for demand-watch (2h), prospect (daily check of mission schedules),
enrich (10 min), digest (daily 08:00). All cron routes require Authorization: Bearer CRON_SECRET.
```
Then: `/test-apis --send` (sends one test message to **you** on each channel).

## Phase 9: End-to-end test and ship
1. Set `SCOUT_TEST_MODE=1` in `.env.local` yourself, then run `npm run dev`.
2. Paste:
   ```
   Use the e2e-tester agent to run docs/e2e-test.md through Playwright MCP, fix any failures
   (fixtures, UI labels, logic), then write tests/e2e/scout.spec.ts from the passing run and
   make npx playwright test pass.
   ```
3. Then:
   ```
   /ship-it first full pipeline
   ```
4. Go live: unset `SCOUT_TEST_MODE`, run one real Prospect mission with small caps (1 city, 1 page), and check the credits on `/usage`.

---

## Everyday prompts
- New API: `/add-tool apollo https://docs.apollo.io`
- New source of demand: `/add-mission upwork-watch`, then write its spec in agent-definition.md first
- Before any commit: `/ship-it <what changed>`
- Review only: *"Use the code-reviewer agent on my current diff."*
- Keys changed: `/test-apis --only hunter`

## Troubleshooting
| Symptom | Fix |
|---|---|
| Hooks fail with `bash\r: not found` or `$'\r'` | The `.sh` files got CRLF line endings: `git add --renormalize .`, or re-save them as LF |
| A hook says `node: command not found` | Install Node 20.12 or newer and make sure `node` is on PATH in Git Bash |
| Stop hook keeps reporting TS errors | That is intended. Ask Claude to fix them; it can't finish with a broken type-check |
| `/test-apis` shows SKIP | Add the named key to `.env.local` yourself |
| Playwright MCP not connected on Windows | Use the `cmd /c` form in Phase 0, step 6 |
