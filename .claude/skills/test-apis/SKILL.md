---
name: test-apis
description: Run Scout's live smoke test against every external API (or one) with the user's real keys, without Claude ever reading the env file, then update the VERIFY checkboxes in docs/api-tests.md. Use for /test-apis, "check my keys", or "are the APIs working".
argument-hint: [--only <tool>] [--send]
allowed-tools: Bash(node scripts/test-apis.mjs:*), Read, Edit
---

# /test-apis $ARGUMENTS

1. Run `node scripts/test-apis.mjs $ARGUMENTS`.
   - The script loads `.env.local` itself (Node `process.loadEnvFile`). **You never read, cat or grep env files** — the hooks block it anyway.
   - Default calls are free or near-free (account/credits endpoints, one SerpAPI search, one Firecrawl page, one PageSpeed run, a ZeroBounce sandbox address). `--send` also sends one test message to the owner on Telegram, email and WhatsApp — only pass it if the user asked.
   - `--only <tool>` runs one check (names: anthropic, supabase, serpapi, firecrawl, freelancer, reddit, hunter, zerobounce, pagespeed, telegram, resend, twilio).
2. Show the results table to the user exactly as printed (PASS / FAIL / SKIP + detail). The script never prints key values; if any output looks like a secret, stop and warn the user.
3. For each PASS, tick the matching `- [ ] VERIFY` lines in `docs/api-tests.md` that the check actually proved, and add `Verified <YYYY-MM-DD>` under the section. Do not tick rules the check did not exercise.
4. For each FAIL: give the most likely cause (wrong key name in `.env.local`, sandbox not joined, domain not verified, quota) and the fix. For SKIP: name the env key the user must add.
5. If a response shape differs from `docs/api-tests.md`, update the doc and the zod schema in `src/lib/tools/<tool>.ts`, then rerun `npx tsc --noEmit`.
