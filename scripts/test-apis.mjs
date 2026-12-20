#!/usr/bin/env node
// Scout live API smoke test. Run: node scripts/test-apis.mjs [--only <tool>] [--send]
// Loads .env.local / .env itself so Claude Code never has to read env files.
// Never prints key values: every output line is passed through redact().
// Default checks are free or ~1 credit each. --send also messages the OWNER (Telegram, email, WhatsApp).

import { existsSync } from "node:fs";

for (const f of [".env.local", ".env"]) {
  if (existsSync(f)) {
    try {
      process.loadEnvFile(f);
    } catch (e) {
      console.error(`Could not load ${f}: ${e.message}`);
    }
  }
}

const args = process.argv.slice(2);
const onlyIdx = args.indexOf("--only");
const only = onlyIdx >= 0 ? args[onlyIdx + 1] : null;
const send = args.includes("--send");
const env = (k) => (process.env[k] || "").trim();

const secretValues = Object.entries(process.env)
  .filter(([k, v]) => /KEY|TOKEN|SECRET|SID|PASSWORD/i.test(k) && v && v.length >= 6)
  .map(([, v]) => v);
const redact = (s) => {
  let out = String(s);
  for (const v of secretValues) out = out.split(v).join("***");
  return out.replace(/(api_key|key|token)=([^&\s]+)/gi, "$1=***");
};

class Skip extends Error {}
const need = (...keys) => {
  const missing = keys.filter((k) => !env(k));
  if (missing.length) throw new Skip(`set ${missing.join(", ")}`);
};

async function http(url, opts = {}, timeoutMs = 30000) {
  const res = await fetch(url, { ...opts, signal: AbortSignal.timeout(timeoutMs) });
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch {}
  if (!res.ok) {
    const msg = json?.error?.message || json?.message || json?.error || text.slice(0, 200);
    throw new Error(`HTTP ${res.status}: ${typeof msg === "string" ? msg : JSON.stringify(msg)}`);
  }
  return json ?? text;
}
const basic = (u, p) => "Basic " + Buffer.from(`${u}:${p}`).toString("base64");

const checks = [
  {
    name: "anthropic",
    async run() {
      need("ANTHROPIC_API_KEY");
      let Anthropic;
      try {
        ({ default: Anthropic } = await import("@anthropic-ai/sdk"));
      } catch {
        throw new Error("@anthropic-ai/sdk not installed (npm i @anthropic-ai/sdk)");
      }
      const client = new Anthropic();
      const m = await client.models.retrieve("claude-opus-5-5");
      return `model ${m.id} available, max_input_tokens=${m.max_input_tokens ?? "?"} (no tokens spent)`;
    },
  },
  {
    name: "supabase",
    async run() {
      need("NEXT_PUBLIC_SUPABASE_URL", "NEXT_PUBLIC_SUPABASE_ANON_KEY", "SUPABASE_SERVICE_ROLE_KEY");
      const base = env("NEXT_PUBLIC_SUPABASE_URL").replace(/\/$/, "");
      await http(`${base}/auth/v1/health`, { headers: { apikey: env("NEXT_PUBLIC_SUPABASE_ANON_KEY") } });
      const sr = env("SUPABASE_SERVICE_ROLE_KEY");
      const res = await fetch(`${base}/rest/v1/missions?select=id&limit=1`, {
        headers: { apikey: sr, Authorization: `Bearer ${sr}` },
        signal: AbortSignal.timeout(15000),
      });
      const note = res.ok ? "missions table reachable" : `missions table not ready (HTTP ${res.status}; run migrations)`;
      return `auth healthy; ${note}`;
    },
  },
  {
    name: "serpapi",
    async run() {
      need("SERPAPI_API_KEY");
      const acct = await http(`https://serpapi.com/account.json?api_key=${env("SERPAPI_API_KEY")}`);
      const q = new URLSearchParams({
        engine: "google_maps",
        q: "dental clinic",
        ll: "@25.2048,55.2708,12z",
        type: "search",
        api_key: env("SERPAPI_API_KEY"),
      });
      const r = await http(`https://serpapi.com/search.json?${q}`, {}, 60000);
      const results = r.local_results || [];
      const first = results[0] || {};
      const fields = ["place_id", "title", "website", "phone", "rating", "reviews"].filter((f) => f in first);
      return `searches left ${acct.total_searches_left ?? acct.plan_searches_left ?? "?"}; maps results=${results.length}; fields seen: ${fields.join(",")} (1 credit)`;
    },
  },
  {
    name: "firecrawl",
    async run() {
      need("FIRECRAWL_API_KEY");
      const r = await http(
        "https://api.firecrawl.dev/v2/scrape",
        {
          method: "POST",
          headers: { Authorization: `Bearer ${env("FIRECRAWL_API_KEY")}`, "Content-Type": "application/json" },
          body: JSON.stringify({ url: "https://example.com", formats: ["markdown"], onlyMainContent: true }),
        },
        60000,
      );
      const d = r.data || {};
      return `markdown ${String(d.markdown || "").length} chars; sourceURL=${d.metadata?.sourceURL ?? d.metadata?.url ?? "?"} (1 credit)`;
    },
  },
  {
    name: "freelancer",
    async run() {
      const q = new URLSearchParams({ query: "chatbot automation", limit: "5", full_description: "true", job_details: "true" });
      const headers = env("FREELANCER_OAUTH_TOKEN") ? { "freelancer-oauth-v1": env("FREELANCER_OAUTH_TOKEN") } : {};
      const r = await http(`https://www.freelancer.com/api/projects/0.1/projects/active/?${q}`, { headers });
      const projects = r.result?.projects || [];
      const p = projects[0];
      const link = p?.seo_url ? `https://www.freelancer.com/projects/${p.seo_url}` : "none";
      return `status=${r.status}; projects=${projects.length}; sample link ${link}${headers["freelancer-oauth-v1"] ? "" : " (no token: public access)"}`;
    },
  },
  {
    name: "reddit",
    async run() {
      need("REDDIT_CLIENT_ID", "REDDIT_CLIENT_SECRET", "REDDIT_USER_AGENT");
      const ua = env("REDDIT_USER_AGENT");
      const tok = await http("https://www.reddit.com/api/v1/access_token", {
        method: "POST",
        headers: {
          Authorization: basic(env("REDDIT_CLIENT_ID"), env("REDDIT_CLIENT_SECRET")),
          "User-Agent": ua,
          "Content-Type": "application/x-www-form-urlencoded",
        },
        body: "grant_type=client_credentials",
      });
      const q = new URLSearchParams({ q: "looking for automation", restrict_sr: "1", sort: "new", t: "week", limit: "5" });
      const r = await http(`https://oauth.reddit.com/r/automation/search?${q}`, {
        headers: { Authorization: `Bearer ${tok.access_token}`, "User-Agent": ua },
      });
      const posts = r.data?.children || [];
      const link = posts[0] ? `https://www.reddit.com${posts[0].data.permalink}` : "none";
      return `oauth ok; posts=${posts.length}; sample ${link}`;
    },
  },
  {
    name: "hunter",
    async run() {
      need("HUNTER_API_KEY");
      const r = await http(`https://api.hunter.io/v2/account?api_key=${env("HUNTER_API_KEY")}`);
      const d = r.data || {};
      const s = d.requests?.searches;
      const v = d.requests?.verifications;
      return `plan=${d.plan_name ?? "?"}; searches used ${s?.used ?? "?"}/${s?.available ?? "?"}; verifications ${v?.used ?? "?"}/${v?.available ?? "?"} (free)`;
    },
  },
  {
    name: "zerobounce",
    async run() {
      need("ZEROBOUNCE_API_KEY");
      const key = env("ZEROBOUNCE_API_KEY");
      const c = await http(`https://api.zerobounce.net/v2/getcredits?api_key=${key}`);
      if (String(c.Credits) === "-1") throw new Error("invalid API key (Credits = -1)");
      const q = new URLSearchParams({ api_key: key, email: "valid@example.com", ip_address: "" });
      const v = await http(`https://api.zerobounce.net/v2/validate?${q}`);
      return `credits=${c.Credits}; sandbox valid@example.com -> status=${v.status} sub_status=${v.sub_status || "-"}`;
    },
  },
  {
    name: "pagespeed",
    async run() {
      need("GOOGLE_PAGESPEED_API_KEY");
      const q = new URLSearchParams({ url: "https://example.com", strategy: "mobile", category: "performance", key: env("GOOGLE_PAGESPEED_API_KEY") });
      const t0 = Date.now();
      const r = await http(`https://www.googleapis.com/pagespeedonline/v5/runPagespeed?${q}`, {}, 90000);
      const score = r.lighthouseResult?.categories?.performance?.score;
      return `mobile performance=${score == null ? "?" : Math.round(score * 100)}; took ${Math.round((Date.now() - t0) / 1000)}s`;
    },
  },
  {
    name: "telegram",
    async run() {
      need("TELEGRAM_BOT_TOKEN");
      const base = `https://api.telegram.org/bot${env("TELEGRAM_BOT_TOKEN")}`;
      const me = await http(`${base}/getMe`);
      let sent = "";
      if (send) {
        need("TELEGRAM_CHAT_ID");
        await http(`${base}/sendMessage`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ chat_id: env("TELEGRAM_CHAT_ID"), text: "<b>Scout</b> test-apis: Telegram OK", parse_mode: "HTML" }),
        });
        sent = "; test message sent";
      }
      return `bot @${me.result?.username}${sent}`;
    },
  },
  {
    name: "resend",
    async run() {
      need("RESEND_API_KEY", "RESEND_FROM_EMAIL");
      const from = env("RESEND_FROM_EMAIL");
      const domain = from.split("@").pop().replace(/>$/, "");
      let note;
      try {
        const r = await http("https://api.resend.com/domains", { headers: { Authorization: `Bearer ${env("RESEND_API_KEY")}` } });
        const d = (r.data || []).find((x) => x.name === domain);
        note = d ? `domain ${domain} status=${d.status}` : `domain ${domain} NOT found in account`;
      } catch (e) {
        note = `could not list domains (${e.message}; sending-only key?)`;
      }
      if (send) {
        need("OWNER_EMAIL");
        await http("https://api.resend.com/emails", {
          method: "POST",
          headers: { Authorization: `Bearer ${env("RESEND_API_KEY")}`, "Content-Type": "application/json" },
          body: JSON.stringify({ from, to: [env("OWNER_EMAIL")], subject: "Scout test-apis", text: "Resend OK" }),
        });
        note += "; test email sent";
      }
      return note;
    },
  },
  {
    name: "twilio",
    async run() {
      need("TWILIO_ACCOUNT_SID", "TWILIO_AUTH_TOKEN");
      const sid = env("TWILIO_ACCOUNT_SID");
      const auth = basic(sid, env("TWILIO_AUTH_TOKEN"));
      const a = await http(`https://api.twilio.com/2010-04-01/Accounts/${sid}.json`, { headers: { Authorization: auth } });
      let note = `account status=${a.status} type=${a.type}`;
      if (send) {
        need("TWILIO_WHATSAPP_FROM", "ALERT_WHATSAPP_TO");
        const wa = (n) => (n.startsWith("whatsapp:") ? n : `whatsapp:${n}`);
        const body = new URLSearchParams({ From: wa(env("TWILIO_WHATSAPP_FROM")), To: wa(env("ALERT_WHATSAPP_TO")), Body: "Scout test-apis: WhatsApp OK" });
        const m = await http(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, {
          method: "POST",
          headers: { Authorization: auth, "Content-Type": "application/x-www-form-urlencoded" },
          body,
        });
        note += `; WhatsApp message ${m.status}`;
      }
      return note;
    },
  },
];

const selected = only ? checks.filter((c) => c.name === only) : checks;
if (only && selected.length === 0) {
  console.error(`Unknown tool "${only}". Choose: ${checks.map((c) => c.name).join(", ")}`);
  process.exit(1);
}

console.log(`Scout API smoke test${send ? " (with --send)" : ""}${process.env.SCOUT_TEST_MODE === "1" ? " — note: SCOUT_TEST_MODE=1 is ignored here, these are live calls" : ""}\n`);
let failed = 0;
for (const c of selected) {
  let status;
  let detail;
  try {
    detail = await c.run();
    status = "PASS";
  } catch (e) {
    if (e instanceof Skip) {
      status = "SKIP";
      detail = e.message;
    } else {
      status = "FAIL";
      detail = e?.name === "TimeoutError" ? "timed out" : e?.message || String(e);
      failed++;
    }
  }
  console.log(`${status.padEnd(5)} ${c.name.padEnd(11)} ${redact(detail)}`);
}
console.log(`\n${failed ? `${failed} check(s) failed.` : "No failures."}`);
process.exit(failed ? 1 : 0);
