// Public Supabase settings. These two are the only values allowed in the browser (CLAUDE.md rule 4).
// They must be read with literal `process.env.NEXT_PUBLIC_*` names so Next.js can inline them.

export function getSupabaseUrl(): string {
  const value = process.env.NEXT_PUBLIC_SUPABASE_URL;
  if (!value) throw new Error("Missing env NEXT_PUBLIC_SUPABASE_URL (set it in .env.local)");
  return value;
}

export function getSupabaseAnonKey(): string {
  const value = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!value) throw new Error("Missing env NEXT_PUBLIC_SUPABASE_ANON_KEY (set it in .env.local)");
  return value;
}
