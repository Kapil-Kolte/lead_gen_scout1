import { redirect } from "next/navigation";
import { Suspense } from "react";

import { createClient } from "@/lib/supabase/server";

import { signOut } from "./login/actions";

// The page reads the session cookie, so it is streamed inside <Suspense> instead of prerendered.
export default function Home() {
  return (
    <Suspense
      fallback={
        <main className="mx-auto w-full max-w-3xl flex-1 px-6 py-12 text-sm text-zinc-500">
          Loading…
        </main>
      }
    >
      <Dashboard />
    </Suspense>
  );
}

async function Dashboard() {
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  const claims = data?.claims;
  if (!claims) redirect("/login");

  const { data: settings } = await supabase
    .from("profiles")
    .select("daily_cost_cap_usd, alert_threshold")
    .maybeSingle();

  return (
    <main className="mx-auto flex w-full max-w-3xl flex-1 flex-col gap-6 px-6 py-12">
      <header className="flex items-center justify-between">
        <h1 className="text-2xl font-semibold">Scout</h1>
        <form action={signOut}>
          <button
            type="submit"
            className="text-sm text-zinc-600 underline dark:text-zinc-400"
          >
            Sign out
          </button>
        </form>
      </header>

      <p className="text-zinc-700 dark:text-zinc-300">
        Signed in as{" "}
        <strong>
          {typeof claims.email === "string" ? claims.email : claims.sub}
        </strong>
        .
      </p>

      <section className="rounded-lg border border-zinc-200 p-4 text-sm dark:border-zinc-800">
        <h2 className="mb-2 font-medium">Your settings</h2>
        {settings ? (
          <ul className="list-inside list-disc text-zinc-700 dark:text-zinc-300">
            <li>
              Daily cost cap: ${Number(settings.daily_cost_cap_usd).toFixed(2)}
            </li>
            <li>Alert threshold: {settings.alert_threshold}</li>
          </ul>
        ) : (
          <p className="text-zinc-600 dark:text-zinc-400">
            No profile row found yet.
          </p>
        )}
      </section>

      <p className="text-sm text-zinc-500">
        Leads, missions and approvals arrive in the next phases.
      </p>
    </main>
  );
}
