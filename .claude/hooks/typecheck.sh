#!/usr/bin/env bash
# Stop hook: type-check the project before Claude finishes its turn.
# Exit 2 + stderr = Claude must keep working and fix the errors.
# Honours stop_hook_active so it can never loop forever.
set -u

input="$(cat)"
project="${CLAUDE_PROJECT_DIR:-$(pwd)}"

active="$(printf '%s' "$input" | node -e '
let d = "";
process.stdin.on("data", c => (d += c)).on("end", () => {
  try { process.stdout.write(JSON.parse(d).stop_hook_active ? "true" : "false"); }
  catch (e) { process.stdout.write("false"); }
});
')"

# Already continuing because of this hook once: let Claude stop (it will report the errors).
[ "$active" = "true" ] && exit 0

cd "$project" || exit 0

# Kit copied before `create-next-app`, or deps not installed yet: nothing to check.
[ -f tsconfig.json ] || exit 0
tsc="node_modules/typescript/bin/tsc"
[ -f "$tsc" ] || exit 0

if out="$(node "$tsc" --noEmit -p tsconfig.json 2>&1)"; then
  exit 0
fi

count="$(printf '%s\n' "$out" | grep -c 'error TS' || true)"
{
  echo "Type-check failed ($count TypeScript errors). Fix them before finishing (CLAUDE.md rule 2):"
  printf '%s\n' "$out" | grep 'error TS' | head -n 40
} >&2
exit 2
