#!/usr/bin/env bash
# af-test.sh — wraps the real test command and records an evidence line.
# Usage (state.json.testRunner): .atomforge/scripts/af-test.sh npm test
# Records ONLY exit code, timing, HEAD, a worktree fingerprint, the unit in `implement` (from
# .atomforge/active.json) and a REDACTED command plus its sha256 — never raw output (output can
# contain secrets/NPI). Exit code is passed through unchanged.
#
# Local evidence is advisory: any process running as you can rewrite it. The verifier of
# record is CI on a clean checkout (see .atomforge/ci/atomforge-verify.yml).
set -uo pipefail
ROOT="$(git rev-parse --show-toplevel)"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EVD="$ROOT/.atomforge/metrics/evidence"
mkdir -p "$EVD"

NOW='import datetime as d;print(d.datetime.now(d.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3]+"Z")'
START="$(python3 -c "$NOW")"
"$@"
CODE=$?
END="$(python3 -c "$NOW")"

# Fingerprint of the working tree (tracked + untracked, minus ignored). Reads files and hashes
# them in Python: nothing is written to .git (an earlier version used `git add -A` on a temp
# index, which copied untracked files such as a non-ignored .env into .git/objects).
TREE="$(cd "$ROOT" && git ls-files -z -co --exclude-standard | python3 -c '
import sys, hashlib
h = hashlib.sha256()
for p in sorted(x for x in sys.stdin.buffer.read().split(b"\0") if x):
    h.update(p + b"\0")
    try:
        with open(p, "rb") as f:
            h.update(hashlib.sha256(f.read()).digest())
    except OSError:
        h.update(b"<missing>")
print(h.hexdigest()[:40])')"
HEAD_SHA="$(git rev-parse --short HEAD 2>/dev/null || echo none)"

python3 - "$HERE" "$EVD/testruns.jsonl" "$ROOT" "$START" "$END" "$CODE" "$HEAD_SHA" "$TREE" "$@" <<'PY'
import hashlib, json, os, shlex, sys
here, path, root, start, end, code, head, tree = sys.argv[1:9]
argv = sys.argv[9:]
sys.path.insert(0, here)
from af_redact import redact
raw = shlex.join(argv)
unit = None
try:
    with open(os.path.join(root, ".atomforge", "active.json"), encoding="utf-8-sig") as f:
        unit = json.load(f).get("unit")
except (OSError, ValueError):
    pass
prev = ""
if os.path.exists(path):
    with open(path, "rb") as f:
        lines = f.read().splitlines()
        if lines:
            prev = hashlib.sha256(lines[-1]).hexdigest()[:16]   # integrity chain (not tamper-proof)
rec = {"ts": start, "end": end, "cmd": redact(raw)[:300],
       "cmd_sha256": hashlib.sha256(raw.encode()).hexdigest(), "exit": int(code),
       "head": head, "tree": tree, "unit": unit, "prev": prev}
with open(path, "a", encoding="utf-8") as f:
    f.write(json.dumps(rec) + "\n")
PY
exit $CODE
