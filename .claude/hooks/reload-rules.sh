#!/usr/bin/env bash
# SessionStart (matcher: compact): stdout is added to Claude's context,
# so the project rules survive /compact and auto-compaction.
set -u

project="${CLAUDE_PROJECT_DIR:-$(pwd)}"
rules="$project/CLAUDE.md"

if [ ! -f "$rules" ]; then
  echo "reload-rules: CLAUDE.md not found at $rules" >&2
  exit 0
fi

echo "=== Context was compacted. Project rules re-loaded from CLAUDE.md — follow them. ==="
cat "$rules"
echo
echo "=== Reminder: plan first; npm run build must pass; never read .env files; secrets server-only; RLS on every table; a proof URL for every point. ==="
exit 0
