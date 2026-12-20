#!/usr/bin/env bash
# PostToolUse: format the file Claude just edited with the project's Prettier.
# Never blocks: if Prettier is not installed or fails, it just reports and exits 0.
set -u

input="$(cat)"
project="${CLAUDE_PROJECT_DIR:-$(pwd)}"

file="$(printf '%s' "$input" | node -e '
let d = "";
process.stdin.on("data", c => (d += c)).on("end", () => {
  try {
    const t = JSON.parse(d).tool_input || {};
    process.stdout.write(String(t.file_path || t.notebook_path || ""));
  } catch (e) {}
});
')"

[ -z "$file" ] && exit 0
[ -f "$file" ] || exit 0

case "$file" in
  *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs|*.json|*.css|*.scss|*.md|*.mdx|*.yml|*.yaml|*.html) ;;
  *) exit 0 ;;
esac

case "$file" in
  */node_modules/*|*/.next/*|*/.git/*) exit 0 ;;
esac

prettier="$project/node_modules/prettier/bin/prettier.cjs"
if [ ! -f "$prettier" ]; then
  exit 0
fi

if ! out="$(node "$prettier" --write --log-level warn "$file" 2>&1)"; then
  echo "format-file: prettier could not format $file (not blocking):" >&2
  printf '%s\n' "$out" | tail -n 20 >&2
fi

exit 0
