---
name: add-mission
description: Add or rebuild one Scout agent mission (Demand Watch, Prospect, Enrich, Assess, or a new one) end to end - prompt, tools, zod output schema, storage, evidence, cron route, notification and test. Use for /add-mission <name> or "build the <name> agent".
argument-hint: <mission-name> (demand-watch | prospect | enrich | assess | new-name)
---

# /add-mission $ARGUMENTS

Build the mission `$ARGUMENTS`. Its spec is in `docs/agent-definition.md` (for a new mission, write the spec section there first and get the user's OK).

## 1. Plan first (show it, then build)
- Trigger (cron schedule and/or "Run" button), inputs (from `icp_profiles` / `missions`), tools used, steps, output schema, tables written, stop conditions and per-run caps (credits, items, minutes), notification.
- Check that every tool it needs already exists in `src/lib/tools/`. If not, run `/add-tool` for it first.

## 2. Build
- `src/lib/agents/<mission>.ts` exporting `run<Mission>(missionRunId: string)`.
- Code does the deterministic steps (fetch, dedupe, paginate, cap). Claude does the judgment steps (classify, extract, score) through `src/lib/tools/claude.ts` with a zod schema per step. Use a tool-use loop only where the spec says the agent picks its own next step (Enrich), with a hard step cap.
- System prompt in `src/lib/agents/prompts/<mission>.ts`: role, the ICP, the output schema in words, "only cite URLs present in the tool results; if unsure, return null".
- Write results idempotently (upsert on the natural keys). Every fact that feeds a score → `evidence` row with `source_url`.
- Update `mission_runs` (`status`, `started_at`, `finished_at`, `stats jsonb`, `error`).
- Route `src/app/api/cron/<mission>/route.ts`: reject unless `Authorization: Bearer ${CRON_SECRET}`; add the schedule to `vercel.json`.
- Owner notification via `src/lib/notify.ts` (Telegram first; Resend digest; WhatsApp only for hot leads ≥ 75).
- Schema change needed? Delegate it to `db-architect`.

## 3. Test
- Fixtures for every tool call in `tests/fixtures/`; with `SCOUT_TEST_MODE=1` the mission must run with no network.
- Add a unit test for the output parser and scoring if the mission scores.
- `npx tsc --noEmit`, `npm run lint`, `npm run build`.
- Ask `code-reviewer` to review the diff; fix blockers.

Report: files, the table rows one run produces with fixtures, credits per real run (estimate), open VERIFY items.
