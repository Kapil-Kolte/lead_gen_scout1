#!/usr/bin/env bash
# PreToolUse guard: blocks any tool touching real env files or the .git folder.
# Exit 2 = block the tool call; the stderr message is shown to Claude.
# Uses Node (always present in a Next.js project) instead of jq to parse the hook JSON.
set -u

input="$(cat)"

# Prints: <tool_name>\t<path>\t<command>  (newlines/tabs in command flattened to spaces)
parsed="$(printf '%s' "$input" | node -e '
let d = "";
process.stdin.on("data", c => (d += c)).on("end", () => {
  try {
    const j = JSON.parse(d);
    const t = j.tool_input || {};
    const p = String(t.file_path || t.notebook_path || t.path || "").replace(/\\/g, "/");
    const c = String(t.command || "").replace(/[\t\r\n]+/g, " ");
    process.stdout.write([j.tool_name || "", p, c].join("\t"));
  } catch (e) {
    process.stdout.write("PARSE_ERROR\t\t");
  }
});
')"

tool="$(printf '%s' "$parsed" | cut -f1)"
path="$(printf '%s' "$parsed" | cut -f2)"
cmd="$(printf '%s' "$parsed" | cut -f3-)"

if [ "$tool" = "PARSE_ERROR" ]; then
  echo "protect-files: could not parse hook input; blocking to be safe." >&2
  exit 2
fi

block() {
  echo "BLOCKED by .claude/hooks/protect-files.sh: $1" >&2
  echo "CLAUDE.md rule: never read or edit real env files or .git internals. Use .env.example for key names and ask the user to set values." >&2
  exit 2
}

is_env_file() {
  # $1 = basename. Real env files: .env, .env.local, .env.production, ... but NOT .env.example
  case "$1" in
    .env.example|.env.sample|.env.template) return 1 ;;
    .env|.env.*) return 0 ;;
    *) return 1 ;;
  esac
}

if [ -n "$path" ]; then
  base="${path##*/}"
  if is_env_file "$base"; then
    block "$tool on env file '$path'"
  fi
  case "/$path/" in
    */.git/*)
      if [ "$tool" != "Read" ]; then
        block "$tool inside .git ('$path')"
      fi
      ;;
  esac
fi

if [ "$tool" = "Bash" ] && [ -n "$cmd" ]; then
  # Any mention of a real env file in a shell command (cat .env, cp .env.local, source .env ...)
  envhits="$(printf '%s' "$cmd" | grep -oE '(^|[^A-Za-z0-9_])\.env(\.[A-Za-z0-9_-]+)*' | sed -E 's/^[^.]//' || true)"
  if [ -n "$envhits" ]; then
    while IFS= read -r hit; do
      [ -z "$hit" ] && continue
      if is_env_file "$hit"; then
        block "shell command references env file '$hit'"
      fi
    done <<EOF
$envhits
EOF
  fi
  # Writing into .git directly (not via git itself)
  if printf '%s' "$cmd" | grep -qE '(>|>>|rm |mv |cp |tee |sed -i)[^|;&]*(^|[ /"'"'"'])\.git/'; then
    block "shell command writes inside .git"
  fi
  if printf '%s' "$cmd" | grep -qE 'git +push +.*(--force|-f( |$))'; then
    block "force push"
  fi
fi

exit 0
