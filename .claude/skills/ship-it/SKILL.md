---
name: ship-it
description: Release gate for Scout - lint, type-check, build, e2e test, code review, then a clean commit. Use only when the user types /ship-it or asks to ship/commit a finished feature.
disable-model-invocation: true
argument-hint: [short description of the change]
---

# /ship-it $ARGUMENTS

Stop at the first failing gate, fix it (or report why you can't), and restart from that gate.

1. `git status` and `git diff --stat` — show what will ship. Make sure no `.env*` file (other than `.env.example`), `node_modules`, `.next` or fixture with real personal data is staged.
2. `npm run lint`
3. `npx tsc --noEmit`
4. `npm run build`
5. E2E: if `tests/e2e/` has specs, run `npx playwright test` (app in `SCOUT_TEST_MODE=1`). Otherwise ask the `e2e-tester` agent to run `docs/e2e-test.md` through Playwright MCP.
6. Ask the `code-reviewer` agent to review `git diff` against `CLAUDE.md`. Fix every **blocker**; list should-fix items for the user.
7. Commit: `git add` the intended files only, then `git commit` with a conventional message (`feat(enrich): ...`) that says what changed and why, plus `$ARGUMENTS` if given.
8. Do **not** push unless the user says so; never force-push, never `git reset --hard`.

Report: each gate's result, the commit hash and message, and open should-fix items.
