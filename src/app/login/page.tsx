import type { Metadata } from "next";
import { Suspense } from "react";

import { safeNextPath } from "@/lib/auth/safe-next";

import { LoginForm } from "./login-form";

export const metadata: Metadata = { title: "Sign in · Scout" };

// The card is prerendered; the parts that depend on the URL (?next, ?error) stream in inside <Suspense>.
export default function LoginPage({ searchParams }: PageProps<"/login">) {
  return (
    <main className="flex flex-1 items-center justify-center bg-zinc-50 px-4 dark:bg-black">
      <div className="w-full max-w-sm rounded-xl bg-white p-8 shadow-sm dark:bg-zinc-950">
        <h1 className="mb-1 text-2xl font-semibold">Scout</h1>
        <p className="mb-6 text-sm text-zinc-600 dark:text-zinc-400">
          Sign in to find and qualify new clients.
        </p>
        <Suspense fallback={<p className="text-sm text-zinc-500">Loading…</p>}>
          <LoginBody searchParams={searchParams} />
        </Suspense>
      </div>
    </main>
  );
}

async function LoginBody({
  searchParams,
}: Pick<PageProps<"/login">, "searchParams">) {
  const params = await searchParams;
  const next = safeNextPath(params.next);
  const authError = params.error === "auth";

  return (
    <>
      {authError && (
        <p role="alert" className="mb-4 text-sm text-red-600">
          That sign-in link is invalid or has expired. Please sign in again.
        </p>
      )}
      <LoginForm next={next} />
    </>
  );
}
