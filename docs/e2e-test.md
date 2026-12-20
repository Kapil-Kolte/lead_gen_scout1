# End-to-end test: "Dental clinics in Dubai"

This test checks the whole chain: create the ICP, then the mission, then Prospect, Enrich and Assess, then the lead card with proof links, then an owner alert. It runs with **`SCOUT_TEST_MODE=1`**, so every external API returns fixtures from `tests/fixtures/`: no credits are used and nothing is sent.

## Preconditions
- `.env.local` has `SCOUT_TEST_MODE=1` and the Supabase keys. The user sets this; Claude never edits env files.
- Migrations are applied, and a test user `e2e@scout.test` exists (`npm run seed:e2e`, or created by the spec's setup step).
- The fixtures exist:
  - `tests/fixtures/serpapi/dental-dubai.json`: 3 clinics, one without a website
  - `tests/fixtures/firecrawl/*`
  - `tests/fixtures/hunter/*`: one clinic with a personal email, confidence 92
  - `tests/fixtures/zerobounce/*`: one `valid`, one `catch-all`
  - `tests/fixtures/pagespeed/*`: one mobile score of 34
  - `tests/fixtures/freelancer/*` and `tests/fixtures/reddit/*`: one matching request post
- The dev server is running: `npm run dev` (http://localhost:3000).

## Steps and expected results

| # | Step | Expected |
|---|---|---|
| 1 | Open `/login` and sign in as the test user | Redirected to `/` and an empty lead list |
| 2 | Open `/settings/icp`. Offer "AI receptionist for clinics", industry "dental clinic", country AE, city Dubai, min budget 1000. Save | A "Saved" toast; reloading shows the same values |
| 3 | Open `/missions`, then "New mission": "Dental · Dubai", type Prospect. Save, then **Run now** | A run row appears with status `running`, then `done` within 60 s |
| 4 | Back on `/` | 3 businesses are listed; each eventually shows a tier badge |
| 5 | Open the clinic that has the verified email | The lead card shows **Fit, Need, Can pay, Reachable**, and the total equals their sum |
| 6 | Expand each check | Every awarded point shows a reason and a proof link (`http(s)://`). No point lacks a link |
| 7 | Check Reachable | Decision maker named with a source link; email marked **valid** (7 points) |
| 8 | Check Need | The PageSpeed point links to `pagespeed.web.dev/analysis?url=…` and shows 34 |
| 9 | Open the clinic with no website | Fewer Reachable points; no invented website or email |
| 10 | Open `/missions` and run the Demand Watch mission | 1 demand signal appears, with a Freelancer or Reddit proof link |
| 11 | Open the notifications log (`/usage` or `/notifications`) | A Telegram alert for the hot lead with status **stubbed** |
| 12 | Open `/usage` | Credits are logged per tool for the runs; the values come from fixtures |

## Negative checks
- Sign in as a second user: the leads from user 1 are **not** visible (RLS).
- View the page source or network responses: no API key values and no `SUPABASE_SERVICE_ROLE_KEY` (search for `sk-`, `service_role`).
- Make a fixture's Hunter confidence 50: that email is not shown as a contact.
- Make the ZeroBounce fixture `spamtrap`: the email is dropped.

## How to run
- **Manually through Claude:** ask `e2e-tester` to "run docs/e2e-test.md". It uses Playwright MCP.
- **As a spec:** `npx playwright test tests/e2e/scout.spec.ts`. The e2e-tester writes this file from a passing manual run.

## Pass criteria
All 12 steps match their expected results, all negative checks hold, and there are no console errors.
