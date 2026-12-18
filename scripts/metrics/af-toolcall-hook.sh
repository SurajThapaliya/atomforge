#!/usr/bin/env bash
# af-toolcall-hook.sh — Claude Code PostToolUse hook. The HARNESS runs this, not the model,
# so the record is independent of the agent's own claims. Stores tool name, file path or a
# REDACTED, truncated command, and time — never tool output.
# Payload fields used: session_id, tool_name, tool_input.file_path, tool_input.command.
# Re-check them against the current Claude Code hooks docs after a Claude Code upgrade.
#
# Never blocks or fails the tool call: any error here is swallowed (exit 0).
# No-op unless .atomforge/state.json has "metrics": {"enabled": true}.
set -uo pipefail
ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE="$ROOT/.atomforge/state.json"
EVD="$ROOT/.atomforge/metrics/evidence"
[ -f "$STATE" ] || exit 0
python3 -c 'import json,sys; sys.exit(0 if (json.load(open(sys.argv[1], encoding="utf-8-sig")).get("metrics") or {}).get("enabled") else 1)' \
  "$STATE" 2>/dev/null || exit 0
mkdir -p "$EVD" 2>/dev/null || exit 0
python3 -c '
import json, sys, datetime
sys.path.insert(0, sys.argv[1])
from af_redact import redact
p = json.load(sys.stdin)
ti = p.get("tool_input") or {}
rec = {
  "ts": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z",
  "session": p.get("session_id"),
  "tool": p.get("tool_name"),
  "file": ti.get("file_path"),
  "command": redact(ti.get("command") or "")[:200] or None,
}
print(json.dumps(rec))
' "$HERE" >> "$EVD/toolcalls.jsonl" 2>/dev/null || true
exit 0
