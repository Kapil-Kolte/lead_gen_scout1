#!/usr/bin/env node
// RLS self-test for the Scout schema. Run: node scripts/rls-check.mjs
// Creates two temporary users (A and B), checks that neither can see or touch the other's rows,
// checks the read-only tables and the generated score/tier, then deletes both users.
// Loads .env.local / .env itself (values already set in the environment win), never prints keys.

import { existsSync } from "node:fs";
import { randomUUID } from "node:crypto";
import { createClient } from "@supabase/supabase-js";

for (const f of [".env.local", ".env"]) {
  if (existsSync(f)) {
    try {
      process.loadEnvFile(f);
    } catch {}
  }
}

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const anonKey = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !anonKey || !serviceKey) {
  console.error("Set NEXT_PUBLIC_SUPABASE_URL, NEXT_PUBLIC_SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY.");
  process.exit(1);
}

const opts = { auth: { persistSession: false, autoRefreshToken: false } };
const admin = createClient(url, serviceKey, opts);
const anon = createClient(url, anonKey, opts);

let failures = 0;
const check = (name, ok, detail = "") => {
  if (!ok) failures++;
  console.log(`${ok ? "PASS" : "FAIL"}  ${name}${detail ? `  (${detail})` : ""}`);
};

const run = randomUUID().slice(0, 8);
const password = `Rls-${randomUUID()}`;
const users = [];

async function makeUser(label) {
  const email = `rls-${label}-${run}@scout.test`;
  const { data, error } = await admin.auth.admin.createUser({ email, password, email_confirm: true });
  if (error) throw new Error(`createUser ${label}: ${error.message}`);
  users.push(data.user.id);
  const client = createClient(url, anonKey, opts);
  const { error: signInError } = await client.auth.signInWithPassword({ email, password });
  if (signInError) throw new Error(`signIn ${label}: ${signInError.message}`);
  return { id: data.user.id, client };
}

try {
  const A = await makeUser("a");
  const B = await makeUser("b");

  // Signup trigger
  const { data: pA } = await A.client.from("profiles").select("user_id, daily_cost_cap_usd, alert_threshold");
  check("signup trigger creates a profile with defaults", pA?.length === 1 && Number(pA[0].daily_cost_cap_usd) === 2 && pA[0].alert_threshold === 70);
  const { data: pB } = await B.client.from("profiles").select("user_id");
  check("B sees only own profile", pB?.length === 1 && pB[0].user_id === B.id);

  // A creates a lead + contact (user_id comes from the auth.uid() default)
  const domain = `smile-dental-${run}.ae`;
  const { data: lead, error: leadErr } = await A.client
    .from("leads")
    .insert({ name: "Smile Dental Dubai", source: "manual", domain, country: "AE", website: `https://${domain}` })
    .select()
    .single();
  check("A can insert own lead", !leadErr && lead?.user_id === A.id, leadErr?.message);

  const { error: dupErr } = await A.client.from("leads").insert({ name: "dup", source: "manual", domain });
  check("duplicate (user_id, domain) is rejected", dupErr?.code === "23505", dupErr?.code);

  const { error: contactErr } = await A.client
    .from("contacts")
    .insert({ lead_id: lead.id, name: "Dr. Test", email: `owner@${domain}`, source_url: `https://${domain}/team` });
  check("A can insert contact on own lead", !contactErr, contactErr?.message);

  // B cannot see or touch A's rows
  const { data: bLeads } = await B.client.from("leads").select("id");
  check("B sees 0 of A's leads", bLeads?.length === 0, `saw ${bLeads?.length}`);

  const { data: bUpd } = await B.client.from("leads").update({ name: "hijacked" }).eq("id", lead.id).select();
  check("B cannot update A's lead", (bUpd?.length ?? 0) === 0);

  const { data: bDel } = await B.client.from("leads").delete().eq("id", lead.id).select();
  check("B cannot delete A's lead", (bDel?.length ?? 0) === 0);

  const { error: spoofErr } = await B.client.from("leads").insert({ name: "spoof", source: "manual", user_id: A.id });
  check("B cannot insert a row owned by A", Boolean(spoofErr), spoofErr?.code);

  const { error: crossErr } = await B.client
    .from("contacts")
    .insert({ lead_id: lead.id, name: "x", source_url: "https://example.com" });
  check("B cannot attach a contact to A's lead", Boolean(crossErr), crossErr?.code);

  const { data: aMove } = await A.client.from("leads").update({ user_id: B.id }).eq("id", lead.id).select();
  check("A cannot hand a lead to B", (aMove?.length ?? 0) === 0 || aMove === null);

  // Server-written tables are read-only for users
  for (const [table, row] of [
    ["runs", { mission: "prospect" }],
    ["run_steps", { run_id: randomUUID(), seq: 0, tool: "fake" }],
    ["jobs", { kind: "digest" }],
    ["alerts", { channel: "telegram", kind: "digest", status: "sent", dedupe_key: "x" }],
  ]) {
    const { error } = await A.client.from(table).insert(row);
    check(`users cannot write ${table} (server only)`, Boolean(error), error?.code);
  }

  // Anonymous access
  const { data: anonLeads, error: anonErr } = await anon.from("leads").select("id");
  check("anonymous users see no leads", Boolean(anonErr) || anonLeads?.length === 0, anonErr?.code);

  // Scores: generated total + tier, proof URL required
  const proof = "https://www.google.com/maps/place/?q=place_id:test";
  const { data: score, error: scoreErr } = await admin
    .from("scores")
    .insert({ user_id: A.id, lead_id: lead.id, fit: 20, need: 20, can_pay: 20, reachable: 10,
      evidence: [{ check: "fit", points: 10, reason: "Dental clinic in Dubai", source_url: proof }] })
    .select("id, total, tier")
    .single();
  check("generated total = 70 and tier = hot", !scoreErr && score?.total === 70 && score?.tier === "hot", scoreErr?.message ?? `${score?.total}/${score?.tier}`);

  const { error: noProofErr } = await admin.from("scores").insert({ user_id: A.id, lead_id: lead.id, fit: 10, need: 0, can_pay: 0, reachable: 0,
    evidence: [{ check: "fit", points: 10, reason: "no url" }] });
  check("score evidence without source_url is rejected", noProofErr?.code === "23514", noProofErr?.code);

  const { error: badUrlErr } = await admin.from("signals").insert({ user_id: A.id, lead_id: lead.id, kind: "site_fact", fact: "bad", source_url: "javascript:alert(1)" });
  check("signal with a non-http URL is rejected", Boolean(badUrlErr), badUrlErr?.code);

  const { data: bScores } = await B.client.from("scores").select("id");
  check("B sees 0 of A's scores", bScores?.length === 0);

  // Money: amount + currency + usd_equivalent together
  const { error: fxErr } = await admin.from("opportunities").insert({
    user_id: A.id, source: "freelancer", external_id: `t-${run}`, title: "Need a chatbot",
    url: "https://www.freelancer.com/projects/test", budget_amount: 500, budget_currency: "INR",
  });
  check("opportunity budget needs amount + currency + usd_equivalent together", fxErr?.code === "23514", fxErr?.code);

  // Server writes a run + step; owner reads them and the daily cost
  const { data: runRow, error: runErr } = await admin.from("runs").insert({ user_id: A.id, mission: "prospect" }).select("id").single();
  const { error: stepErr } = runErr ? { error: runErr } : await admin.from("run_steps")
    .insert({ user_id: A.id, run_id: runRow.id, seq: 0, tool: "claude", cost_usd_equivalent: 0.0125 });
  check("service role writes runs and run_steps", !runErr && !stepErr, (runErr ?? stepErr)?.message);

  const { data: aSteps } = await A.client.from("run_steps").select("id");
  check("A reads own run_steps", aSteps?.length === 1);
  const { data: bSteps } = await B.client.from("run_steps").select("id");
  check("B sees 0 of A's run_steps", bSteps?.length === 0);

  const { data: cost, error: costErr } = await A.client.rpc("daily_cost_usd", { p_user: A.id });
  check("daily_cost_usd returns A's spend", !costErr && Number(cost) === 0.0125, costErr?.message ?? String(cost));
  const { data: bCost } = await B.client.rpc("daily_cost_usd", { p_user: A.id });
  check("B cannot read A's spend (RLS gives 0)", Number(bCost) === 0, String(bCost));
} catch (e) {
  failures++;
  console.log(`FAIL  unexpected error: ${e.message}`);
} finally {
  for (const id of users) await admin.auth.admin.deleteUser(id);
  console.log(`\ncleaned up ${users.length} test user(s).`);
}

console.log(failures ? `\n${failures} check(s) failed.` : "\nAll RLS checks passed.");
process.exit(failures ? 1 : 0);
