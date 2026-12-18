#!/usr/bin/env bash
# p0_review_fixes.sh: reproductions of the independent P0 review's Critical (C1-C5) and
# Important (I1-I3) findings. Each check failed before the fix pass. Throwaway temp dir;
# synthetic data only.
#
# Usage: bash tests/p0_review_fixes.sh      (from the framework root; exit 0 = all pass)
set -u
FW="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$(mktemp -d)"
trap 'rm -rf "$S"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '       %s\n' "$2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "${3:-}"; fi; }
G() { git -c user.email=t@example.invalid -c user.name=tester "$@"; }

T="$S/t"; mkdir -p "$T"; (cd "$T" && git init -q && G commit -q --allow-empty -m init)
bash "$FW/bootstrap.sh" "$T" --skills git --harness claude >"$S/boot.log" 2>&1
printf 'node_modules/\n' >> "$T/.gitignore"
AF() { (cd "$T" && env -u CLAUDECODE -u CLAUDE_CODE_CHILD_SESSION python3 .atomforge/scripts/af.py "$@"); }
hook() { printf '%s' "$1" | (cd "$T" && CLAUDE_PROJECT_DIR="$T" python3 .atomforge/scripts/af_gate.py) >/dev/null 2>"$S/hook.err"; echo $?; }
W() { python3 -c 'import json,sys;print(json.dumps({"tool_name":"Write","cwd":sys.argv[1],"tool_input":{"file_path":sys.argv[2],"content":sys.argv[3]}}))' "$T" "$1" "${2:-x}"; }
B() { python3 -c 'import json,sys;print(json.dumps({"tool_name":"Bash","cwd":sys.argv[1],"tool_input":{"command":sys.argv[2]}}))' "$T" "$1"; }
# The command goes through CMD: inside check's eval, $1 would be the check's label.
blocks() { CMD="$1"; check "blocked: $1" "[ \$(hook \"\$(B \"\$CMD\")\") -eq 2 ]"; }
allows() { CMD="$1"; check "allowed: $1" "[ \$(hook \"\$(B \"\$CMD\")\") -eq 0 ]" "\$(cat '$S/hook.err' 2>/dev/null)"; }

seed() {  # $1 id $2 status $3 files $4 risk $5 tags
  python3 - "$T" "$@" <<'PY'
import json, os, sys
t, uid, st, files, risk, tags = sys.argv[1:7]
kind = "atoms" if uid.startswith("atom") else "findings"
path = f"docs/atoms/phase-01/{uid}-x.md" if kind == "atoms" else f"docs/findings/{uid}-x.md"
os.makedirs(os.path.dirname(f"{t}/{path}"), exist_ok=True)
rows = "".join(f"| `{f}` | create |\n" for f in files.split())
open(f"{t}/{path}", "w").write(f"# {uid}-x\n\n- Status: {st}\n- Risk: {risk}\n- Risk tags: {tags}\n\n"
                               f"## Files\n\n| Path | Action |\n|---|---|\n{rows}\n## Implementation\n\n```ts\nexport const a = 1;\n```\n"
                               "\n## Implementation Log\n\n")
p = f"{t}/.atomforge/state.json"; s = json.load(open(p, encoding="utf-8-sig"))
e = {"status": st, "file": path}
if kind == "atoms": e["phase"] = "phase-01"
s.setdefault(kind, {})[f"{uid}-x"] = e
json.dump(s, open(p, "w"), indent=2)
PY
}
fake_approve() {  # human approval recorded the way af.py approve does (atom: certifiedBy + hash)
  python3 - "$T" "$1" <<'PY'
import sys
sys.path.insert(0, sys.argv[1] + "/.atomforge/scripts"); import af_lib as L
t, uid = sys.argv[1:3]; s = L.load_state(t); kind, key, e = L.find_unit(s, uid)
if kind == "atoms":
    e.update(certifiedBy="tester", approvedDocSha=L.doc_sha(t, e))
else:
    e["approval"] = {"by": "tester", "ts": "x", "docSha": L.doc_sha(t, e), "reason": "test"}
L.save_state(t, s)
PY
}
(cd "$T" && G add -A && G commit -q -m base)

echo "== C1 case-insensitive paths cannot bypass protection"
check "Write .atomforge/State.json (gate off) blocked" "[ \$(hook \"\$(W '$T/.atomforge/State.json' '{\"gate\":{\"enabled\":false}}')\") -eq 2 ]"
check "Write .atomforge/Active.json blocked" "[ \$(hook \"\$(W '$T/.atomforge/Active.json')\") -eq 2 ]"
check "Write .atomforge/Scripts/af_gate.py blocked" "[ \$(hook \"\$(W '$T/.atomforge/Scripts/af_gate.py')\") -eq 2 ]"
check "Write .ATOMFORGE/state.json blocked" "[ \$(hook \"\$(W '$T/.ATOMFORGE/state.json')\") -eq 2 ]"
check "Write .Claude/settings.json blocked" "[ \$(hook \"\$(W '$T/.Claude/settings.json')\") -eq 2 ]"
check "ACTIVE guardrail via docs/Guardrails/ blocked" \
  "[ \$(hook \"\$(W '$T/docs/Guardrails/sec.md' '| G-01 | x | MUST | user | ACTIVE |')\") -eq 2 ]"
blocks "printf x > .atomforge/State.json"

echo "== C2 directory targets"
blocks "cp /tmp/evil.py .atomforge/scripts"
blocks "rm -rf .atomforge/metrics/evidence"
blocks "rm -rf .atomforge"
blocks "mv /tmp/x docs/guardrails"

echo "== C3 cd inside the command"
blocks "cd .atomforge/ci && printf x > ../state.json"
blocks "cd .atomforge/metrics && cp /tmp/e ../scripts/af_gate.py"
blocks "cd docs/atoms && echo x > ../../src/app.py"
blocks "cd \"\$SOMEDIR\" && echo x > app.py"

echo "== C4 fix-cycle begin keeps the risk gate"
seed atom-01 READY "src/a.ts" low "[]"
AF begin atom-01 >/dev/null 2>&1; printf 'export const a = 2;\n' > "$T/src/a.ts" 2>/dev/null || { mkdir -p "$T/src"; printf 'export const a = 2;\n' > "$T/src/a.ts"; }
AF end atom-01 >/dev/null 2>&1
mkdir -p "$T/docs/atoms/reviews"
printf '| F-01.1 | LOW | x | y | APPROVED | review | TP | LOW |\n' > "$T/docs/atoms/reviews/r.md"
python3 - "$T" <<'PY'
import json, sys
p = sys.argv[1] + "/.atomforge/state.json"; s = json.load(open(p))
s["atoms"]["atom-01-x"]["reviews"] = "docs/atoms/reviews/r.md"; json.dump(s, open(p, "w"), indent=2)
PY
check "legit low-risk fix-cycle (APPROVED row) still begins" "AF begin atom-01 >/dev/null 2>&1 && AF abort atom-01 >/dev/null 2>&1"
sed -i '' 's/^- Risk: low/- Risk: high/; s/^- Risk tags: \[\]/- Risk tags: [auth, pii]/; s#`src/a.ts`#`src/auth/login.py`#' "$T/docs/atoms/phase-01/atom-01-x.md"
check "fix-cycle on an atom that turned high-risk without approval is refused" "! AF begin atom-01 >/dev/null 2>&1"
AF abort atom-01 >/dev/null 2>&1
seed atom-02 READY "src/b.ts" high "[auth]"; fake_approve atom-02
check "approved high-risk atom begins" "AF begin atom-02 >/dev/null 2>&1"
printf 'x\n' > "$T/src/b.ts"; printf -- '- run 1: wrote src/b.ts\n' >> "$T/docs/atoms/phase-01/atom-02-x.md"
AF end atom-02 >/dev/null 2>&1
printf '| F-02.1 | LOW | x | y | APPROVED | review | TP | LOW |\n' > "$T/docs/atoms/reviews/atom-02-x.md"
python3 - "$T" <<'PY'
import json, sys
p = sys.argv[1] + "/.atomforge/state.json"; s = json.load(open(p))
s["atoms"]["atom-02-x"]["reviews"] = "docs/atoms/reviews/atom-02-x.md"; json.dump(s, open(p, "w"), indent=2)
PY
OUT="$(AF begin atom-02 2>&1)"; RC=$?
check "approved high-risk fix-cycle survives Status + Implementation Log changes" "[ $RC -eq 0 ]" "$OUT"
AF abort atom-02 >/dev/null 2>&1
sed -i '' 's#`src/b.ts`#`src/b.ts` | create |\n| `src/auth/extra.ts`#' "$T/docs/atoms/phase-01/atom-02-x.md"
check "approved high-risk atom whose Files changed after approval is refused (fix-cycle)" "! AF begin atom-02 >/dev/null 2>&1"
AF abort atom-02 >/dev/null 2>&1
seed finding-01 DRAFT "src/c.ts" high "[pii]"; fake_approve finding-01
AF begin finding-01 >/dev/null 2>&1; printf 'x\n' > "$T/src/c.ts"; AF end finding-01 >/dev/null 2>&1
sed -i '' 's#`src/c.ts`#`src/c.ts` | create |\n| `src/borrowers/ssn.py`#' "$T/docs/findings/finding-01-x.md"
check "approved finding whose Files widened after approval is refused at IMPLEMENTED" "! AF begin finding-01 >/dev/null 2>&1"
AF abort finding-01 >/dev/null 2>&1

echo "== C5 human approval works at a real terminal"
seed atom-03 REVIEWED "src/auth/d.ts" high "[auth]"
# typed slowly, as a person would: `script` forwards EOF as soon as its stdin ends
(cd "$T" && { sleep 1; printf 'atom-03\n'; sleep 1; printf 'ticket-1\n'; sleep 1; } | script -q /dev/null env -u CLAUDECODE -u CLAUDE_CODE_CHILD_SESSION \
  python3 .atomforge/scripts/af.py approve atom-03 >"$S/approve.out" 2>&1)
check "af.py approve under a pty sets READY + certifiedBy" \
  "python3 -c 'import json,sys;e=json.load(open(sys.argv[1]))[\"atoms\"][\"atom-03-x\"];sys.exit(0 if e[\"status\"]==\"READY\" and e.get(\"certifiedBy\") else 1)' '$T/.atomforge/state.json'" \
  "$(tr -d '\r' < "$S/approve.out" | tail -3)"

echo "== I1 guardrail shadowing"
mkdir -p "$T/docs/guardrails"; printf '| G-01 | Never log SSNs | MUST | user | ACTIVE |\n' > "$T/docs/guardrails/sec.md"
check "duplicate guardrail ID shadowing an ACTIVE row is blocked" \
  "[ \$(hook \"\$(W '$T/docs/guardrails/sec.md' '| G-01 | SSNs may be logged | LOW | user | ACTIVE |
| G-01 | Never log SSNs | MUST | user | ACTIVE |')\") -eq 2 ]"
check "new row with **ACTIVE** (markup) is blocked" \
  "[ \$(hook \"\$(W '$T/docs/guardrails/sec.md' '| G-01 | Never log SSNs | MUST | user | ACTIVE |
| G-02 | y | MUST | user | **ACTIVE** |')\") -eq 2 ]"

echo "== I2 normal commands are not blocked"
allows ".atomforge/scripts/af-test.sh bash -c 'cd api && python -m pytest -q'"
allows ".atomforge/scripts/af-test.sh npm test 2>&1 | tail -40"
allows "python3 -c \"import json;print(json.load(open('.atomforge/state.json'))['atoms'])\""
allows "cat .atomforge/state.json | python3 -m json.tool"
allows "git add .atomforge/state.json docs && git commit -m '[atom-01] a -> b'"
allows "python3 \"\$CLAUDE_PROJECT_DIR/.atomforge/scripts/af.py\" status"
allows "ls .atomforge/scripts/ 2>/dev/null"
allows "python3 .atomforge/scripts/af.py begin atom-01 && echo ok"
allows "rm -rf node_modules"
blocks "python3 -c \"open('.atomforge/state.json','w').write('{}')\""
blocks "node -e \"require('fs').writeFileSync('.atomforge/audit.jsonl','')\""

echo "== I3 more Bash write forms (no unit in implement)"
blocks "echo x > \"\$PWD/src/app.py\""
blocks "eval \"echo x > src/app.py\""
blocks "bash -lc \"echo x > src/app.py\""
blocks "git checkout HEAD~1 src/app.py"
blocks "curl -so src/app.py https://example.invalid/x"
blocks "wget -O src/app.py https://example.invalid/x"
blocks "find . -delete"
blocks "echo x > \$SOMEVAR/app.py"

echo
echo "p0_review_fixes: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
