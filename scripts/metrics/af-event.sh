#!/usr/bin/env bash
# af-event.sh — append one CLAIM event to .atomforge/metrics/events.jsonl.
# Usage: .atomforge/scripts/af-event.sh '{"cmd":"commit","unit":"atom-05","sha":"d4e5f6a"}'
#
# Fills in ts (UTC, millisecond precision — af_verify compares it with recorded test runs),
# model and promptVersion (from state.json.metrics) unless the JSON already has them.
# Refuses invalid JSON or an event without cmd/unit. No-op when metrics is disabled.
# Writes only to events.jsonl — never to evidence/.
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
python3 - "$ROOT" "${1:?usage: af-event.sh '<json>'}" <<'PY'
import datetime as d, json, sys
from pathlib import Path
root, raw = Path(sys.argv[1]), sys.argv[2]
state = json.loads((root / ".atomforge" / "state.json").read_text(encoding="utf-8-sig"))
m = state.get("metrics") or {}
if not m.get("enabled"):
    sys.exit(0)
try:
    ev = json.loads(raw)
except json.JSONDecodeError as e:
    sys.exit(f"af-event: invalid JSON: {e}")
if not isinstance(ev, dict) or not ev.get("cmd") or not ev.get("unit"):
    sys.exit("af-event: event needs at least \"cmd\" and \"unit\"")
out = {"ts": d.datetime.now(d.timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")}
out.update({k: v for k, v in ev.items() if k != "ts"})   # caller fields first ...
out.update({"model": m.get("model"), "promptVersion": m.get("promptVersion")})  # ... script fields win
# provenance (P1-7): which prompt text produced this claim, and was it the installed one
import hashlib
def sha16(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()[:16] if p.is_file() else None
cmd_md = root / ".atomforge" / "commands" / f"{ev.get('cmd')}.md"
out["promptSha"] = sha16(cmd_md)
out["instructionsSha"] = sha16(root / ".atomforge" / "master-instructions.md")
try:
    files = json.loads((root / ".atomforge" / "manifest.json").read_text(encoding="utf-8-sig")).get("files") or {}
except (OSError, ValueError):
    files = {}
rel = f".atomforge/commands/{ev.get('cmd')}.md"
if rel in files and cmd_md.is_file():
    out["promptModified"] = hashlib.sha256(cmd_md.read_bytes()).hexdigest() != files[rel]
else:
    out.pop("promptModified", None)                         # never the caller's claim
# events go to one fixed file: a setting cannot point them at the audit log or anywhere else
path = root / ".atomforge" / "metrics" / "events.jsonl"
path.parent.mkdir(parents=True, exist_ok=True)
with open(path, "a", encoding="utf-8") as f:
    f.write(json.dumps(out, separators=(",", ":")) + "\n")
print(f"event: {out['cmd']} {out['unit']}")
PY
