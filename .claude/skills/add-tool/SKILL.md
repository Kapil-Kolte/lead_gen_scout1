---
name: add-tool
description: Add a new external API tool to Scout (typed server-only client, fixture, env key name, live smoke test and api-tests.md entry). Use when the user says "add a tool", "integrate <API>", or /add-tool <name>.
argument-hint: <tool-name> [docs-url]
---

# /add-tool $ARGUMENTS

Add the external API named in `$ARGUMENTS` to Scout. Follow these steps in order and plan first.

1. **Plan** (show it before coding): the endpoint(s) Scout will call, auth method, env key name(s), cost per call, rate limit, which agent mission uses it, what counts as evidence (the source URL).
2. **Document** — add a section to `docs/api-tests.md` using the same layout as the others (Endpoint / Auth / Limits & cost / Fields we use / Data rules / Pitfalls / Smoke test / `- [ ] VERIFY` lines). Mark every assumption from public docs as `VERIFY`.
3. **Env** — add the key name(s) to `.env.example` with an empty value. Never open `.env` or `.env.local`; tell the user which key to set.
4. **Client** — delegate to the `integration-builder` agent: `src/lib/tools/<tool>.ts` with `import "server-only"`, zod schemas, retry helper, `logUsage`, `SCOUT_TEST_MODE` fixture support, `sourceUrl` on every result.
5. **Fixture** — `tests/fixtures/<tool>/default.json` with fake but realistically shaped data.
6. **Smoke test** — add a cheap check (prefer a free account/credits endpoint) to the `checks` array in `scripts/test-apis.mjs`, following the existing pattern (`skip` when the key is missing, never print key values).
7. **Rules** — if the tool adds a data rule, add one line under "Data rules" in `CLAUDE.md`.
8. **Verify** — `npx tsc --noEmit`, `npm run lint`, `npm run build`, then `node scripts/test-apis.mjs --only <tool>`. Report PASS/FAIL/SKIP.

Done when the build passes and the smoke test is PASS (or SKIP with the exact key the user must add).
